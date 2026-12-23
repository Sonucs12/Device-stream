import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../../../core/formatters.dart';

/// Isolate playback position and buffer updates.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.player});

  final Player player;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    // Listening to the length too keeps the total right while nothing plays yet.
    return StreamBuilder<Duration>(
      stream: player.stream.duration,
      initialData: player.state.duration,
      builder: (context, _) => _bar(player),
    );
  }

  Widget _bar(Player player) {
    return StreamBuilder<Duration>(
      stream: player.stream.position,
      initialData: player.state.position,
      builder: (context, snapshot) {
        final total = player.state.duration.inMilliseconds.toDouble();
        final max = total > 0 ? total : 1.0;
        final value = (_dragging ?? snapshot.data!.inMilliseconds.toDouble())
            .clamp(0.0, max);
        final buffered = player.state.buffer.inMilliseconds
            .toDouble()
            .clamp(0.0, max);
        const style = TextStyle(color: Colors.white);
        return Row(
          children: [
            Text(
              formatDuration(Duration(milliseconds: value.round())),
              style: style,
            ),
            Expanded(
              child: Slider(
                value: value,
                secondaryTrackValue: buffered,
                max: max,
                onChanged: (v) => setState(() => _dragging = v),
                onChangeEnd: (v) async {
                  await player.seek(Duration(milliseconds: v.round()));
                  if (mounted) setState(() => _dragging = null);
                },
              ),
            ),
            Text(formatDuration(player.state.duration), style: style),
          ],
        );
      },
    );
  }
}
