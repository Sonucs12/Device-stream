import 'package:flutter/material.dart';

/// Match the shared settings-row typography in NotesNav without changing
/// global ListTile styles or the layout of unrelated screens.
TextStyle? settingsRowTitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyLarge?.copyWith(
    color: theme.colorScheme.onSurface,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    letterSpacing: 0,
    height: 1.3,
  );
}

TextStyle? settingsRowSubtitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.onSurfaceVariant,
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 1.25,
  );
}
