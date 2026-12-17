import 'package:flutter/material.dart';

/// A progress bar with one line of text. It repaints on its own, so a moving
/// bar never repaints the card or list around it.
class ProgressLine extends StatelessWidget {
  const ProgressLine({
    super.key,
    required this.text,
    this.value,
    this.showBar = true,
    this.spacing = 4,
    this.style,
  });

  /// Null shows an indeterminate bar.
  final double? value;
  final String text;
  final bool showBar;
  final double spacing;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing,
      children: [
        if (showBar) LinearProgressIndicator(value: value),
        Text(text, style: style),
      ],
    ),
  );
}
