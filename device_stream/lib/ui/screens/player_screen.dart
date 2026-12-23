import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../services/android_bridge.dart';
import '../../services/local_video_library.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/dialog_details.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../client/remote_client.dart';
import '../../controllers/player_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import '../widgets/download_button.dart';
import '../widgets/messages.dart';
import '../widgets/remote_file_menu.dart';
import '../widgets/player/player_controls.dart';
import '../widgets/player/player_gestures.dart';

/// Stream media directly from the host.
/// Keys: Space play/pause, arrows seek/volume, F fullscreen, M mute, N/P next/previous, Esc exit.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    this.client,
    required this.playlist,
    required this.subtitleFiles,
    required this.initialIndex,
    this.transfers,
    this.onNowPlaying,
  });

  /// Null when the files are stored on this device.
  final RemoteClient? client;
  final List<RemoteEntry> playlist;
  final List<RemoteEntry> subtitleFiles;
  final int initialIndex;
  final TransferController? transfers;

  /// Reports the file being played, and null on leaving.
  final ValueChanged<String?>? onNowPlaying;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> with WidgetsBindingObserver {
  late final PlayerController _controller;
  late final StreamSubscription<String> _errors;
  late final StreamSubscription<void> _failures;
  final _visible = ValueNotifier(true);
  Timer? _hideTimer;
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      // Follow the sensor in all four directions, even when Android's rotation is locked.
      AndroidBridge.setOrientation('auto');
      WidgetsBinding.instance.addObserver(this);
      WidgetsBinding.instance.addPostFrameCallback((_) => didChangeMetrics());
    }
    _controller = PlayerController(
      client: widget.client,
      playlist: widget.playlist,
      subtitleFiles: widget.subtitleFiles,
      initialIndex: widget.initialIndex,
    );
    _errors = _controller.player.stream.error.listen((message) {
      // Files on this phone report through [PlayerController.failures] instead.
      if (mounted && widget.client != null && !_controller.reconnecting.value) {
        showMessage(context, 'Playback problem: $message', error: true);
      }
    });
    _failures = _controller.failures.listen((_) {
      if (!mounted) return;
      showMessage(
        context,
        "This video can't be played. The file may be missing or damaged.",
        error: true,
      );
      LocalVideoLibrary.instance.refresh(force: true);
      Navigator.of(context).maybePop();
    });
    _controller.index.addListener(_report);
    _report();
    _show();
  }

  void _report() => widget.onNowPlaying?.call(_controller.current.name);

  @override
  void dispose() {
    widget.onNowPlaying?.call(null);
    _hideTimer?.cancel();
    _errors.cancel();
    _failures.cancel();
    _visible.dispose();
    _locked.dispose();
    _controller.dispose();
    if (Platform.isAndroid) {
      WidgetsBinding.instance.removeObserver(this);
      _rotationTimer?.cancel();
      AndroidBridge.setOrientation('default');
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else if (_fullscreen) {
      defaultExitNativeFullscreen();
    }
    super.dispose();
  }

  /// Shows the controls and hides them again after a few quiet seconds.
  void _show() {
    _visible.value = true;
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (_controller.player.state.playing &&
          _controller.current.kind == MediaKind.video) {
        _visible.value = false;
      }
    });
  }

  /// A click or tap anywhere on the picture.
  void _togglePlay() {
    _controller.player.playOrPause();
    _show();
  }

  /// On a phone one tap shows or hides the buttons.
  void _toggleControls() {
    if (_visible.value) {
      _hideTimer?.cancel();
      _visible.value = false;
    } else {
      _show();
    }
  }

  Timer? _rotationTimer;

  /// Turning the phone to landscape hides the system bars; portrait shows them.
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final view = View.of(context);
    final landscape = view.physicalSize.width > view.physicalSize.height;
    if (landscape == _fullscreen) return;
    setState(() => _fullscreen = landscape);
    SystemChrome.setEnabledSystemUIMode(
      landscape ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  /// The button turns the phone to the other direction, then rotation is free again.
  void _turnPhone() {
    AndroidBridge.setOrientation(_fullscreen ? 'portrait' : 'landscape');
    _rotationTimer?.cancel();
    _rotationTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) AndroidBridge.setOrientation(_locked.value ? 'locked' : 'auto');
    });
  }

  final _locked = ValueNotifier(false);

  void _toggleLock() {
    _locked.value = !_locked.value;
    AndroidBridge.setOrientation(_locked.value ? 'locked' : 'auto');
    _show();
  }

  Future<void> _toggleFullscreen() async {
    if (Platform.isAndroid) {
      _turnPhone();
      return;
    }
    setState(() => _fullscreen = !_fullscreen);
    await (_fullscreen
        ? defaultEnterNativeFullscreen()
        : defaultExitNativeFullscreen());
  }

  void _leave() => Navigator.of(context).maybePop();

  Future<void> _openDefault(RemoteEntry entry) async {
    final transfers = widget.transfers;
    final client = widget.client;
    if (transfers == null || client == null) return;
    final message = await transfers.openRemote(client, entry);
    if (mounted && message != null) showMessage(context, message);
  }

  Future<void> _playlist() => showAppBottomSheet<void>(
    context: context,
    maxWidth: 560,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: ValueListenableBuilder(
              valueListenable: _controller.index,
              builder: (_, index, _) => ListView.builder(
                primary: true,
                shrinkWrap: true,
                itemCount: widget.playlist.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: DialogHeading(icon: Icons.queue_music, title: 'Playlist'),
                    );
                  }
                  final i = index - 1;
                  final entry = widget.playlist[i];
                  void menu([Offset? position]) {
                    final client = widget.client;
                    if (client == null) return;
                    showRemoteFileMenu(context, entry: entry, position: position,
                      allowOpen: client.downloadsAllowed.value,
                      onOpen: () => _openDefault(entry));
                  }
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onSecondaryTapDown: Platform.isWindows ? (details) => menu(details.globalPosition) : null,
                    child: ListTile(
                      selected: index == i,
                      leading: Icon(entry.kind == MediaKind.audio ? Icons.music_note : Icons.movie_outlined),
                      title: Text(entry.name),
                      trailing: index == i ? const Icon(Icons.play_arrow) : null,
                      onLongPress: Platform.isAndroid ? () => menu() : null,
                      onTap: () {
                        _controller.jumpTo(i);
                        Navigator.pop(sheetContext);
                        _show();
                      },
                    ),
                  );
                },
              ),
      ),
    ),
  );

  Map<ShortcutActivator, VoidCallback> get _shortcuts {
    void run(VoidCallback action) {
      action();
      _show();
    }

    final c = _controller;
    return {
      const SingleActivator(LogicalKeyboardKey.space): () =>
          run(c.player.playOrPause),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
          run(() => c.seekBy(const Duration(seconds: -10))),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
          run(() => c.seekBy(const Duration(seconds: 10))),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          run(() => c.changeVolume(5)),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          run(() => c.changeVolume(-5)),
      const SingleActivator(LogicalKeyboardKey.keyM): () => run(c.toggleMute),
      const SingleActivator(LogicalKeyboardKey.keyN): () => run(c.next),
      const SingleActivator(LogicalKeyboardKey.keyP): () => run(c.previous),
      const SingleActivator(LogicalKeyboardKey.keyF): _toggleFullscreen,
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          _fullscreen ? _toggleFullscreen() : _leave(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: CallbackShortcuts(
        bindings: _shortcuts,
        child: Focus(
          autofocus: true,
          child: MouseRegion(
            onHover: (_) => _show(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _picture(),
                if (_controller.current.kind != MediaKind.audio)
                  PlayerGestures(
                  controller: _controller,
                  onTap: Platform.isAndroid ? _toggleControls : _togglePlay,
                  onDoubleTap: Platform.isAndroid ? _togglePlay : _toggleFullscreen,
                ),
                ValueListenableBuilder(
                  valueListenable: _controller.reconnecting,
                  builder: (_, waiting, _) => waiting
                      ? const IgnorePointer(
                          child: _PlaybackWait(label: 'Reconnecting…'),
                        )
                      : StreamBuilder<bool>(
                          stream: _controller.player.stream.buffering,
                          initialData: _controller.player.state.buffering,
                          builder: (_, snapshot) => snapshot.data == true
                              ? const IgnorePointer(
                                  child: _PlaybackWait(label: 'Buffering…'),
                                )
                              : const SizedBox.shrink(),
                        ),
                ),
                ValueListenableBuilder(
                  valueListenable: _visible,
                  builder: (_, visible, child) => IgnorePointer(
                    ignoring: !visible,
                    child: AnimatedOpacity(
                      opacity: visible ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: child,
                    ),
                  ),
                  // Keeps keyboard focus on the screen, not on a button.
                  child: ExcludeFocus(
                    child: Listener(
                      onPointerDown: (_) => _show(),
                      child: PlayerControls(
                        controller: _controller,
                        fullscreen: _fullscreen,
                        onFullscreen: _toggleFullscreen,
                        onBack: _leave,
                        onPlaylist: _playlist,
                        orientationLock: Platform.isAndroid
                            ? ValueListenableBuilder(
                                valueListenable: _locked,
                                builder: (_, locked, _) => IconButton(
                                  tooltip: locked ? 'Unlock rotation' : 'Lock rotation',
                                  icon: Icon(locked ? Icons.screen_lock_rotation : Icons.screen_rotation),
                                  onPressed: _toggleLock,
                                ),
                              )
                            : null,
                        download: widget.client == null || widget.transfers == null
                            ? const SizedBox.shrink()
                            : ValueListenableBuilder(
                                valueListenable: _controller.index,
                                builder: (_, _, _) => DownloadButton(
                                  key: ValueKey(_controller.current.path),
                                  transfers: widget.transfers!,
                                  client: widget.client!,
                                  entry: _controller.current,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _picture() => ValueListenableBuilder(
        valueListenable: _controller.index,
        builder: (_, _, _) {
          if (_controller.current.kind == MediaKind.audio) {
            return const ColoredBox(color: Colors.black);
          }
          return ValueListenableBuilder(
            valueListenable: _controller.fit,
            builder: (_, fit, _) => Video(
              controller: _controller.video,
              controls: NoVideoControls,
              fit: fit,
            ),
          );
        },
      );
}

class _PlaybackWait extends StatelessWidget {
  const _PlaybackWait({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, -0.5),
      child: Chip(
        avatar: const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: Text(label),
      ),
    );
  }
}
