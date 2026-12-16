import 'package:device_stream/ui/screens/about_screen.dart';
import 'package:device_stream/ui/screens/user_guide_screen.dart';
import 'package:device_stream/ui/widgets/page_body.dart';
import 'package:device_stream/ui/widgets/guide_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('guide opens instructions for watching without copying', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: UserGuideScreen()));
    await tester.tap(find.text('Watch without copying'));
    await tester.pumpAndSettle();
    expect(find.text('Connect and watch'), findsOneWidget);
    expect(find.textContaining('Select folder'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guide includes Ecosystem pairing and automatic sync', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: UserGuideScreen()));
    await tester.ensureVisible(find.text('Ecosystem'));
    await tester.tap(find.text('Ecosystem'));
    await tester.pumpAndSettle();
    expect(find.text('Pair your devices'), findsOneWidget);
    expect(find.text('Automatic sync and reconnect'), findsOneWidget);
    expect(find.textContaining('Auto-sync copied text', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guide uses compact card spacing without changing the page header', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: UserGuideScreen()));
    final body = tester.widget<PageBody>(find.byType(PageBody));
    expect(body.spacing, PageBody.cardGap);
    expect(PageBody.headerGap, 16);
    expect(tester.widget<Card>(find.byType(Card).first).margin, EdgeInsets.zero);
  });

  testWidgets('transfer guide previews the current sender and receiver actions', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: GuidePreview(section: 'On the receiver')),
    ));
    expect(find.text('Show QR'), findsOneWidget);
    expect(find.text('Scan to receive (Android)'), findsOneWidget);
    expect(find.text('Nearby'), findsNothing);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: GuidePreview(section: 'On the sender')),
    ));
    expect(find.text('Show sender QR'), findsOneWidget);
    expect(find.text('Nearby'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('about describes the app and developer', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Why I created it'), findsOneWidget);
    expect(find.text('Sonu Kumar'), findsOneWidget);
    expect(find.text('My GitHub'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
