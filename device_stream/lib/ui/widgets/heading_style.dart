import 'package:flutter/material.dart';

/// The same heading typography for section cards, dialogs and sheet titles.
TextStyle headingStyle(TextTheme text, ColorScheme colors) =>
    (text.titleMedium ?? const TextStyle(fontSize: 16)).copyWith(
      color: colors.onSurface,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      letterSpacing: .1,
      height: 1.3,
    );

TextStyle appHeadingStyle(BuildContext context) {
  final theme = Theme.of(context);
  return headingStyle(theme.textTheme, theme.colorScheme);
}
