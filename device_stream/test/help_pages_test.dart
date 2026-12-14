import 'package:device_stream/ui/screens/about_screen.dart';
import 'package:device_stream/ui/screens/user_guide_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('guide opens instructions for watching without copying', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: UserGuideScreen()));
    await tester.tap(find.text('Watch without copying'));
    await tester.pumpAndSettle();
    expect(find.text('Connect and watch'), findsOneWidget);
    expect(find.textContaining('Choose a folder'), findsOneWidget);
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
