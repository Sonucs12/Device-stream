import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_stream/ui/widgets/action_buttons.dart';

void main() {
  testWidgets('Windows screen actions use equal widths in one row', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    Widget view(double width) => MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: width, child: ActionButtons(windowsRow: true, children: [
        FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.screen_share_outlined), label: const Text('Share my screen')),
        OutlinedButton.icon(onPressed: () {}, icon: const Icon(Icons.cast_connected), label: const Text('View phone screen')),
      ])),
    )));
    await tester.pumpWidget(view(600));
    final share = find.byType(FilledButton);
    final viewPhone = find.byType(OutlinedButton);
    expect(tester.getCenter(share).dy, closeTo(tester.getCenter(viewPhone).dy, .1));
    expect(tester.getSize(share).width, closeTo(tester.getSize(viewPhone).width, .1));
    await tester.pumpWidget(view(300));
    expect(tester.getCenter(viewPhone).dy, greaterThan(tester.getCenter(share).dy));
    expect(tester.takeException(), isNull);
  });
}
