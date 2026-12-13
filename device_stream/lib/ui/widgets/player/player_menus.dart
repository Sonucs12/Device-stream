import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../../../controllers/player_controller.dart';
import '../messages.dart';
import '../options_sheet.dart';

String _trackLabel(String id, String? title, String? language) {
  if (id == 'auto') return 'Automatic';
  if (id == 'no') return 'Off';
  final parts = [
    if (title != null) title,
    if (language != null) language,
  ];
  return parts.isEmpty ? 'Track $id' : parts.join(' · ');
}

Future<void> chooseAudio(BuildContext context, PlayerController c) async {
  final track = await showOptions<AudioTrack>(
    context,
    title: 'Audio track',
    selected: c.player.state.track.audio,
    options: [
      for (final t in c.player.state.tracks.audio)
        Option(t, _trackLabel(t.id, t.title, t.language)),
    ],
  );
  if (track != null) await c.player.setAudioTrack(track);
}

Future<void> chooseSubtitle(BuildContext context, PlayerController c) async {
  // Values are either a track inside the video or a file on the host.
  final choice = await showOptions<Object>(
    context,
    title: 'Subtitles',
    selected: c.player.state.track.subtitle,
    options: [
      for (final t in c.player.state.tracks.subtitle)
        Option(t, _trackLabel(t.id, t.title, t.language)),
      for (final file in c.subtitleFiles)
        Option(file, file.name, icon: Icons.description),
    ],
  );
  if (choice == null) return;
  if (choice is SubtitleTrack) {
    await c.player.setSubtitleTrack(choice);
    return;
  }
  try {
    final file = c.subtitleFiles.firstWhere((f) => f == choice);
    await c.useSubtitleFile(file);
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not load subtitles.');
  }
}

Future<void> chooseSpeed(BuildContext context, PlayerController c) async {
  final speed = await showOptions<double>(
    context,
    title: 'Playback speed',
    selected: c.player.state.rate,
    options: [for (final s in PlayerController.speeds) Option(s, '$s×')],
  );
  if (speed != null) await c.player.setRate(speed);
}

Future<void> chooseFit(BuildContext context, PlayerController c) async {
  final fit = await showOptions<BoxFit>(
    context,
    title: 'Picture size',
    selected: c.fit.value,
    options: const [
      Option(BoxFit.contain, 'Fit to screen'),
      Option(BoxFit.cover, 'Zoom to fill'),
      Option(BoxFit.fill, 'Stretch'),
    ],
  );
  if (fit != null) c.fit.value = fit;
}
