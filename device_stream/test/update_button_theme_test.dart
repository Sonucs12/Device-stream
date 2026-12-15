import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/busy_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('update action uses theme colors when busy and ready ($brightness)',
        (tester) async {
      final theme = appTheme(brightness);
      final busy = ValueNotifier(false);
      addTearDown(busy.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: busy,
            builder: (_, loading, _) => BusyButton(
              label: 'Install update',
              busyLabel: 'Preparing installation…',
              icon: Icons.system_update,
              style: const ButtonStyle(animationDuration: Duration.zero),
              busy: loading,
              onPressed: loading ? null : () {},
            ),
          ),
        ),
      ));

      Color? labelColor(String label) =>
          DefaultTextStyle.of(tester.element(find.text(label))).style.color;

      expect(labelColor('Install update'), theme.colorScheme.onPrimary);
      busy.value = true;
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull);
      // Material rounds opacity to an 8-bit alpha channel (97/255).
      expect(labelColor('Preparing installation…')?.toARGB32(),
          theme.colorScheme.onSurface.withValues(alpha: .38).toARGB32());

      busy.value = false;
      await tester.pump();
      expect(labelColor('Install update'), theme.colorScheme.onPrimary);
      expect(IconTheme.of(tester.element(find.byIcon(Icons.system_update))).color,
          theme.colorScheme.onPrimary);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
