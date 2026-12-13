import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../client/remote_client.dart';
import '../models/remote_entry.dart';
import '../services/resume_store.dart';

/// Playback of the media files in one folder. It continues from where a file
/// was stopped, and reconnects by itself when the network drops.
class PlayerController {
  PlayerController({
    required this.client,
    required this.playlist,
    required this.subtitleFiles,
    required int initialIndex,
  }) : index = ValueNotifier(initialIndex) {
    video = VideoController(player);
    _subscriptions = [
      player.stream.position.listen(_track),
      player.stream.completed.listen(_onCompleted),
    ];
    _watchdog = Timer.periodic(const Duration(seconds: 4), (_) => _check());
    _open();
  }

  static const speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 3.0];

  final RemoteClient client;
  final List<RemoteEntry> playlist;
  final List<RemoteEntry> subtitleFiles;
  final player = Player();
  late final VideoController video;
  late final List<StreamSubscription<Object?>> _subscriptions;
  late final Timer _watchdog;
  final _resume = ResumeStore.instance;

  final ValueNotifier<int> index;
  final fit = ValueNotifier(BoxFit.contain);
  final repeat = ValueNotifier(false);
  final reconnecting = ValueNotifier(false);

  Duration _last = Duration.zero;
  bool _wasPlaying = true;
  bool _checking = false;
  bool _disposed = false;

  RemoteEntry get current => playlist[index.value];
  bool get hasPrevious => index.value > 0;
  bool get hasNext => index.value < playlist.length - 1;

  String get _key => '${client.deviceName}|${current.path}|${current.size}';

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
    final text = await client.readText(file.path);
    await player.setSubtitleTrack(
      SubtitleTrack.data(text, title: file.name),
    );
  }

  void _track(Duration position) {
    // A broken stream can report zero; that must not erase the real position.
    if (reconnecting.value || position < const Duration(seconds: 1)) return;
    _last = position;
    _resume.remember(_key, position, player.state.duration);
  }

  void _onCompleted(bool done) {
    if (!done || reconnecting.value) return;
    final total = player.state.duration;
    // Ending far from the end means the connection broke.
    if (total > Duration.zero && total - _last > const Duration(seconds: 5)) {
      _recover();
    } else if (!repeat.value && hasNext) {
      next();
    }
  }

  Future<void> _check() async {
    if (_checking || reconnecting.value) return;
    _checking = true;
    try {
      await client.ping().timeout(const Duration(seconds: 3));
    } on RemoteException catch (e) {
      if (!e.accessRemoved) await _recover();
    } catch (_) {
      await _recover();
    } finally {
      _checking = false;
    }
  }

  /// Waits for the device to come back, then continues at the same position.
  Future<void> _recover() async {
    if (reconnecting.value || _disposed) return;
    _wasPlaying = player.state.playing || player.state.completed;
    reconnecting.value = true;
    final file = index.value;
    while (!_disposed && file == index.value) {
      if (await client.reconnect()) break;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (_disposed) return;
    if (file == index.value) await _open(at: _last, play: _wasPlaying);
    reconnecting.value = false;
  }

  void _jump(int to) {
    if (to < 0 || to >= playlist.length) return;
    _resume.save();
    index.value = to;
    _last = Duration.zero;
    _open();
  }

  Future<void> _open({Duration? at, bool play = true}) async {
    await _resume.load();
    if (_disposed) return;
    final start = at ?? _resume.position(_key);
    _last = start;
    await player.open(
      Media(
        client.fileUri(current.path).toString(),
        httpHeaders: client.headers,
        start: start,
      ),
      play: play,
    );
  }

  void dispose() {
    _disposed = true;
    _resume.save();
    _watchdog.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    index.dispose();
    fit.dispose();
    repeat.dispose();
    reconnecting.dispose();
    player.dispose();
  }
}
