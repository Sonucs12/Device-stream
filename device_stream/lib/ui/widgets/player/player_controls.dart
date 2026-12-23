import 'package:flutter/material.dart';

import '../../../controllers/player_controller.dart';
import '../../../core/media_types.dart';
import '../options_sheet.dart';
import 'player_menus.dart';
import 'seek_bar.dart';

/// Video controls; overflow tools on narrow screens.
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    required this.controller,
    required this.fullscreen,
    required this.onFullscreen,
    required this.onBack,
    required this.download,
    this.onPlaylist,
    this.orientationLock,
  });

  final PlayerController controller;
  final bool fullscreen;
  final VoidCallback onFullscreen;
  final VoidCallback onBack;
  final Widget download;
  final VoidCallback? onPlaylist;

  /// Keeps the picture in its current direction. Null where the phone cannot turn.
  final Widget? orientationLock;

  static const _skip = Duration(seconds: 10);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    if (controller.current.kind == MediaKind.audio) return _music(context, wide);
    return IconTheme(
      data: const IconThemeData(color: Colors.white),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black87,
                    Colors.transparent,
                    Colors.black87,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  _topBar(),
                  Expanded(child: Center(child: _transport())),
                  SeekBar(player: controller.player),
                  _toolBar(context, wide),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _music(BuildContext context, bool wide) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          _topBar(),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 280,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 16,
                    children: [
                      Container(
                        width: 180,
                        height: 180,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(Icons.music_note_rounded, size: 84, color: Theme.of(context).colorScheme.primary),
                      ),
                      ValueListenableBuilder(
                        valueListenable: controller.index,
                        builder: (_, index, _) => Column(
                          spacing: 8,
                          children: [
                            Text(controller.current.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
                            Text('${index + 1} of ${controller.playlist.length}', style: const TextStyle(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SeekBar(player: controller.player),
          _transport(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ValueListenableBuilder(
                valueListenable: controller.repeat,
                builder: (_, repeat, _) => _button(repeat ? Icons.repeat_one_on : Icons.repeat_one,
                  'Repeat this track', controller.toggleRepeat),
              ),
              _button(Icons.speed, 'Playback speed', () => chooseSpeed(context, controller)),
              StreamBuilder<double>(
                stream: controller.player.stream.volume,
                initialData: controller.player.state.volume,
                builder: (_, snapshot) => _button(snapshot.data == 0 ? Icons.volume_off : Icons.volume_up,
                  'Mute', controller.toggleMute),
              ),
              if (wide)
                StreamBuilder<double>(
                  stream: controller.player.stream.volume,
                  initialData: controller.player.state.volume,
                  builder: (_, snapshot) => SizedBox(width: 100, child: Slider(
                    value: snapshot.data!.clamp(0.0, 100.0),
                    max: 100,
                    onChanged: controller.player.setVolume,
                  )),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _topBar() => Row(
        children: [
          _button(Icons.arrow_back, 'Back', onBack),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: controller.index,
              builder: (_, _, _) => Text(
                controller.current.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
          ),
          if (orientationLock != null) orientationLock!,
          if (onPlaylist != null) _button(Icons.queue_music, 'Playlist', onPlaylist),
          download,
        ],
      );

  Widget _transport() => ValueListenableBuilder(
        valueListenable: controller.index,
        builder: (_, _, _) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              _button(
                Icons.skip_previous,
                'Previous',
                controller.hasPrevious ? controller.previous : null,
                size: 36,
              ),
              _button(
                Icons.replay_10,
                'Back 10 seconds',
                () => controller.seekBy(-_skip),
                size: 36,
              ),
              StreamBuilder<bool>(
                stream: controller.player.stream.playing,
                initialData: controller.player.state.playing,
                builder: (_, snapshot) => _button(
                  snapshot.data! ? Icons.pause_circle : Icons.play_circle,
                  snapshot.data! ? 'Pause' : 'Play',
                  controller.player.playOrPause,
                  size: 64,
                ),
              ),
              _button(
                Icons.forward_10,
                'Forward 10 seconds',
                () => controller.seekBy(_skip),
                size: 36,
              ),
              _button(
                Icons.skip_next,
                'Next',
                controller.hasNext ? controller.next : null,
                size: 36,
              ),
            ],
          ),
        ),
      );

  Widget _toolBar(BuildContext context, bool wide) {
    final player = controller.player;
    return Row(
      children: [
        if (wide) ...[
          StreamBuilder<double>(
            stream: player.stream.volume,
            initialData: player.state.volume,
            builder: (_, snapshot) {
              final volume = snapshot.data!.clamp(0.0, 100.0);
              return Row(
                children: [
                  _button(
                    volume == 0 ? Icons.volume_off : Icons.volume_up,
                    'Mute',
                    controller.toggleMute,
                  ),
                  SizedBox(
                    width: 120,
                    child: Slider(
                      value: volume,
                      max: 100,
                      onChanged: player.setVolume,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        const Spacer(),
        _button(
          Icons.subtitles,
          'Subtitles',
          () => chooseSubtitle(context, controller),
        ),
        if (wide) ...[
          _button(
            Icons.audiotrack,
            'Audio track',
            () => chooseAudio(context, controller),
          ),
          _button(
            Icons.speed,
            'Speed',
            () => chooseSpeed(context, controller),
          ),
          _button(
            Icons.aspect_ratio,
            'Picture size',
            () => chooseFit(context, controller),
          ),
          ValueListenableBuilder(
            valueListenable: controller.repeat,
            builder: (_, repeat, _) => _button(
              repeat ? Icons.repeat_one_on : Icons.repeat_one,
              'Repeat this file',
              controller.toggleRepeat,
            ),
          ),
        ],
        _button(
          fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
          'Full screen',
          onFullscreen,
        ),
        if (!wide)
          _button(Icons.more_vert, 'More', () => _more(context)),
      ],
    );
  }

  Future<void> _more(BuildContext context) async {
    final muted = controller.player.state.volume == 0;
    final repeating = controller.repeat.value;
    final action = await showOptions<String>(
      context,
      title: 'More',
      options: [
        const Option('audio', 'Audio track', icon: Icons.audiotrack),
        const Option('speed', 'Playback speed', icon: Icons.speed),
        const Option('fit', 'Picture size', icon: Icons.aspect_ratio),
        Option(
          'repeat',
          repeating ? 'Stop repeating' : 'Repeat this file',
          icon: Icons.repeat_one,
        ),
        Option('mute', muted ? 'Unmute' : 'Mute', icon: Icons.volume_off),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'audio':
        await chooseAudio(context, controller);
      case 'speed':
        await chooseSpeed(context, controller);
      case 'fit':
        await chooseFit(context, controller);
      case 'repeat':
        await controller.toggleRepeat();
      case 'mute':
        controller.toggleMute();
    }
  }

  Widget _button(
    IconData icon,
    String tooltip,
    VoidCallback? onPressed, {
    double size = 26,
  }) =>
      IconButton(
        onPressed: onPressed,
        icon: Icon(icon),
        iconSize: size,
        tooltip: tooltip,
        color: Colors.white,
        disabledColor: Colors.white30,
      );
}
