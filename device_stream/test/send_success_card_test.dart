import 'package:device_stream/ui/widgets/send_success_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('success animation settles and allows another selection', (tester) async {
    var picks = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      SendSuccessCard(count: 5, onMore: () { picks++; }))));
    await tester.pumpAndSettle();
    expect(find.text('5 files sent successfully'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('Send more files'));
    expect(picks, 1);
    expect(tester.takeException(), isNull);
  });
}
