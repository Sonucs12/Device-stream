import 'package:flutter/material.dart';

/// Secondary text in the theme's quieter colour.
class MutedText extends StatelessWidget {
  const MutedText(this.text, {super.key, this.height, this.textAlign});

  final String text;
  final double? height;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      textAlign: textAlign,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: height,
      ),
    );
  }
}
