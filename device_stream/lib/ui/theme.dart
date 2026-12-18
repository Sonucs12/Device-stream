import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'widgets/heading_style.dart';

const _seed = Color(0xFF00897B);

/// A hand pointer over everything that can be clicked.
final _pointer = WidgetStateProperty.resolveWith<MouseCursor?>(
  (states) => states.contains(WidgetState.disabled)
      ? SystemMouseCursors.basic
      : SystemMouseCursors.click,
);

ThemeData appTheme(Brightness brightness) {
  final mobile = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  final colors = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
  );
  final button = ButtonStyle(mouseCursor: _pointer);
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  final base = ThemeData(colorScheme: colors).textTheme;
  // Shared compact body typography for multiline content on both platforms.
  // Keep font sizes, weights, colors and the existing heading styles.
  final typography = base.copyWith(
    bodyLarge: base.bodyLarge?.copyWith(height: 1.25),
    bodyMedium: base.bodyMedium?.copyWith(height: 1.2),
    bodySmall: base.bodySmall?.copyWith(height: 1.2),
  );
  return ThemeData(
    colorScheme: colors,
    textTheme: typography,
    dialogTheme: DialogThemeData(
      // Standard dialogs must not grow with long filenames or messages.
      // Media previews can explicitly opt into a larger viewport.
      insetPadding: mobile
          ? const EdgeInsets.symmetric(horizontal: 24, vertical: 24)
          : null,
      constraints: mobile
          ? const BoxConstraints(minWidth: 320, maxWidth: 480)
          : const BoxConstraints(minWidth: 280, maxWidth: 480),
      titleTextStyle: headingStyle(typography, colors),
      contentTextStyle: typography.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: colors.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    iconButtonTheme: IconButtonThemeData(style: button),
    segmentedButtonTheme: SegmentedButtonThemeData(style: button),
    switchTheme: SwitchThemeData(mouseCursor: _pointer),
    progressIndicatorTheme: ProgressIndicatorThemeData(linearMinHeight: 6,
      borderRadius: BorderRadius.circular(3), trackGap: 0, stopIndicatorRadius: 0,
      strokeCap: StrokeCap.round),
    // Padding keeps the hover highlight away from the text.
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      shape: rounded,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    ),
  );
}
