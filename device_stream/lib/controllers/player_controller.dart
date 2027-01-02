import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../client/remote_client.dart';
import '../core/media_types.dart';
import '../core/playback_cache.dart';
import '../models/remote_entry.dart';
import '../services/android_bridge.dart';
import '../services/local_video_library.dart';
import '../services/local_watch_history.dart';
import '../services/resume_store.dart';

/// Folder playback with resume and reconnect.
/// Without a [client] it plays files stored on this device.
class PlayerController {
  PlayerController({
    this.client,
    required this.playlist,
    required this.subtitleFiles,
    required int initialIndex,
  }) : index = ValueNotifier(initialIndex) {
    video = VideoController(
      player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    _subscriptions = [
      player.stream.position.listen(_track),
      player.stream.completed.listen(_onCompleted),
      player.stream.error.listen(_onError),
    ];
    _watchdog = Timer.periodic(const Duration(seconds: 4), (_) => _check());
    _open();
  }

  static const speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 3.0];

  final RemoteClient? client;
  final List<RemoteEntry> playlist;
  final List<RemoteEntry> subtitleFiles;
  final player = Player(
    configuration: const PlayerConfiguration(bufferSize: 32 * mib),
  );
  late final VideoController video;
  late final List<StreamSubscription<Object?>> _subscriptions;
  late final Timer _watchdog;
  final _resume = ResumeStore.instance;
  final _history = LocalWatchHistory.instance;

  final ValueNotifier<int> index;
  final fit = ValueNotifier(BoxFit.contain);
  final repeat = ValueNotifier(false);
  final reconnecting = ValueNotifier(false);

  Duration _last = Duration.zero;
  bool _wasPlaying = true;
  bool _checking = false;
  bool _disposed = false;
  bool _opening = false;
  int _openVersion = 0;
  int? _appliedCache;
  Future<void> _cacheWork = Future<void>.value();

  RemoteEntry get current => playlist[index.value];
  bool get hasPrevious => index.value > 0;
  bool get hasNext => index.value < playlist.length - 1;

  String get _key => '${client?.deviceName}|${current.path}|${current.size}';

  void jumpTo(int index) => _jump(index);
  void previous() => _jump(index.value - 1);
  void next() => _jump(index.value + 1);

  void seekBy(Duration offset) {
    var target = player.state.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    final end = player.state.duration;
    if (end > Duration.zero && target > end) target = end;
    player.seek(target);
  }

  void changeVolume(double delta) =>
      player.setVolume((player.state.volume + delta).clamp(0, 100));

  double _volumeBeforeMute = 100;

  void toggleMute() {
    final volume = player.state.volume;
    if (volume > 0) _volumeBeforeMute = volume;
    player.setVolume(volume > 0 ? 0 : _volumeBeforeMute);
  }

  Future<void> toggleRepeat() async {
    repeat.value = !repeat.value;
    await player.setPlaylistMode(
      repeat.value ? PlaylistMode.single : PlaylistMode.none,
    );
  }

  /// Loads a subtitle file that sits next to the video on the host.
  Future<void> useSubtitleFile(RemoteEntry file) async {
    final source = client;
    if (source == null) return;
    final text = await source.readText(file.path);
    await player.setSubtitleTrack(
      SubtitleTrack.data(text, title: file.name),
    );
  }

  void _track(Duration position) {
    // A broken stream can report zero; that must not erase the real position.
    if (reconnecting.value || position < const Duration(seconds: 1)) return;
    _last = position;
    if (client == null) {
      _history.update(current.path, position, player.state.duration);
    } else {
      _resume.remember(_key, position, player.state.duration);
    }
  }

  /// True while a file on this phone is retried through a file handle.
  bool fdRetrying = false;
  bool _triedFd = false;
  bool _failed = false;

  /// Fires once when a file on this phone cannot be played at all.
  final _failures = StreamController<void>.broadcast();
  Stream<void> get failures => _failures.stream;

  void _fail() {
    if (_failed || _disposed) return;
    _failed = true;
    _failures.add(null);
  }

  // Messages that mean the file itself could not be opened. Decoder warnings do not.
  static const _fileErrors = [
    'failed to open',
    'cannot open file',
    'no such file',
    'failed to recognize file format',
    'invalid data found',
  ];

  // Some phones refuse a plain path; Android still hands out a handle.
  void _onError(String message) {
    if (client != null || _failed || _disposed) return;
    final lower = message.toLowerCase();
    if (!_fileErrors.any(lower.contains)) return;
    final version = _openVersion;
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (_disposed || _failed || version != _openVersion) return;
      // The picture started anyway, so the message was only a warning.
      if (player.state.duration > Duration.zero) return;
      if (_triedFd) {
        fdRetrying = false;
        _fail();
        return;
      }
      _triedFd = true;
      fdRetrying = true;
      unawaited(_openByHandle(version));
    });
  }

  Future<void> _openByHandle(int version) async {
    try {
      final fd = await LocalVideoLibrary.instance.openFd(current.path);
      if (_disposed || version != _openVersion) return;
      if (fd == null) {
        fdRetrying = false;
        _fail();
        return;
      }
      await player.open(Media('fd://$fd', start: _last), play: true);
    } catch (_) {
      fdRetrying = false;
      _fail();
    }
  }

  void _onCompleted(bool done) {
    if (!done || reconnecting.value) return;
    final total = player.state.duration;
    // A file that never opened has not finished.
    if (client == null && (fdRetrying || total <= Duration.zero)) return;
    // Ending far from the end means the connection broke.
    if (client != null &&
        total > Duration.zero &&
        total - _last > const Duration(seconds: 5)) {
      _recover();
    } else if (!repeat.value && hasNext) {
      next();
    }
  }

  /// Tune compressed-packet caching without altering the original video.
  Future<void> _setCache(int forwardMiB, int version) {
    return _cacheWork = _cacheWork.then((_) async {
      if (_disposed || version != _openVersion ||
          _appliedCache == forwardMiB) return;
      final native = player.platform;
      if (native is! NativePlayer) return;
      try {
        // Keep a small backward cache; the host supports byte-range seeking.
        await native.setProperty('demuxer-max-back-bytes', '${8 * mib}');
        if (_disposed || version != _openVersion) return;
        await native.setProperty('demuxer-max-bytes', '${forwardMiB * mib}');
        if (!_disposed && version == _openVersion) {
          _appliedCache = forwardMiB;
        } else {
          _appliedCache = null;
        }
      } catch (_) {
        // Unsupported native tuning must not prevent normal playback.
        _appliedCache = null;
      }
    });
  }

  Future<void> _tuneCache() async {
    if (_opening || _disposed || reconnecting.value) return;
    final version = _openVersion;
    final cap = await AndroidBridge.playbackCacheCap();
    if (_disposed || _opening || version != _openVersion) return;
    final params = player.state.videoParams;
    await _setCache(
      playbackCacheMiB(
        audio: current.kind == MediaKind.audio,
        memoryCapMiB: cap,
        width: params.w,
        height: params.h,
        fileBytes: current.size,
        duration: player.state.duration,
      ),
      version,
    );
  }

  Future<void> _check() async {
    final source = client;
    if (source == null) {
      // A file on this phone cannot disconnect; just keep the position safe.
      unawaited(_history.save());
      return;
    }
    if (_disposed || _checking || reconnecting.value) return;
    _checking = true;
    try {
      await source.ping().timeout(const Duration(seconds: 3));
    } on RemoteException catch (e) {
      if (!e.accessRemoved) await _recover();
    } catch (_) {
      await _recover();
    } finally {
      _checking = false;
    }
    if (!_disposed) await _tuneCache();
  }

  /// Waits for the device to come back, then continues at the same position.
  Future<void> _recover() async {
    final source = client;
    if (source == null || reconnecting.value || _disposed) return;
    _wasPlaying = player.state.playing || player.state.completed;
    reconnecting.value = true;
    final file = index.value;
    while (!_disposed && file == index.value) {
      if (await source.reconnect()) break;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (_disposed) return;
    if (file == index.value) await _open(at: _last, play: _wasPlaying);
    reconnecting.value = false;
  }

  void _jump(int to) {
    if (to < 0 || to >= playlist.length) return;
    _resume.save();
    _history.flush();
    index.value = to;
    _last = Duration.zero;
    _open();
  }

  Future<void> _open({Duration? at, bool play = true}) async {
    final version = ++_openVersion;
    // An internet link has no file handle to fall back to.
    _triedFd = current.path.startsWith('http');
    _failed = false;
    fdRetrying = false;
    _opening = true;
    try {
      await _resume.load();
      await _history.load();
      final source = client;
      if (source != null) {
        final cap = await AndroidBridge.playbackCacheCap();
        if (_disposed || version != _openVersion) return;
        await _setCache(
          playbackCacheMiB(
            audio: current.kind == MediaKind.audio,
            memoryCapMiB: cap,
          ),
          version,
        );
      }
      if (_disposed || version != _openVersion) return;
      final start = at ??
          (source == null
              ? _history.position(current.path)
              : _resume.position(_key));
      _last = start;
      await player.open(
        Media(
          source == null ? current.path : source.fileUri(current.path).toString(),
          start: start,
        ),
        play: play,
      );
    } finally {
      if (!_disposed && version == _openVersion) {
        _opening = false;
      }
    }
  }

  void dispose() {
    _disposed = true;
    _resume.save();
    _history.flush();
    _watchdog.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    unawaited(_failures.close());
    index.dispose();
    fit.dispose();
    repeat.dispose();
    reconnecting.dispose();
    player.dispose();
  }
}
