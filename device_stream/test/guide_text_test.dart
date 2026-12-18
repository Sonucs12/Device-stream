import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_stream/ui/widgets/guide_text.dart';
import 'package:device_stream/ui/screens/user_guide_screen.dart';

void main() {
  testWidgets('guide keywords are bold without showing markup', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: GuideText('First **Open**, then **Select** a file.'))));
    final text = tester.widget<Text>(find.descendant(of: find.byType(GuideText), matching: find.byType(Text)));
    final span = text.textSpan! as TextSpan;
    expect(span.toPlainText(), 'First Open, then Select a file.');
    final bold = span.children!.whereType<TextSpan>()
      .where((s) => s.style?.fontWeight == FontWeight.w700).map((s) => s.text);
    expect(bold, ['Open', 'Select']);
  });

  testWidgets('Windows installation guide is available offline', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WindowsInstallGuideScreen()));
    expect(find.text('Install on Windows'), findsOneWidget);
    expect(find.text('Recommended installation'), findsOneWidget);
    expect(find.textContaining('MyStream-Setup.exe', findRichText: true), findsWidgets);
    expect(find.textContaining('DeviceStream-Setup.exe', findRichText: true), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
