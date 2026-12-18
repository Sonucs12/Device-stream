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
        if (showBar) AppLinearProgress(value: value),
        Text(text, style: style),
      ],
    ),
  );
}

class AppLinearProgress extends StatelessWidget {
  const AppLinearProgress({super.key, required this.value, this.height = 6});
  final double? value;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget bar(double? v) => ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(value: v, minHeight: height,
        borderRadius: BorderRadius.circular(height / 2), trackGap: 0, stopIndicatorRadius: 0),
    );
    return RepaintBoundary(child: value == null ? bar(null) :
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value!.clamp(0.0, 1.0).toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (context, fraction, child) => bar(fraction),
      ));
  }
}
