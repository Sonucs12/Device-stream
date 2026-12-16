import 'package:device_stream/ui/widgets/online_dot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('receive status centers the indicator and label together', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox(
      width: 300,
      child: OnlineDot(online: true, label: 'Ready to receive',
        alignment: MainAxisAlignment.center),
    ))));
    final dot = find.byType(OnlineDot);
    final row = tester.widget<Row>(find.descendant(of: dot, matching: find.byType(Row)));
    expect(row.mainAxisAlignment, MainAxisAlignment.center);
    final bounds = tester.getRect(dot);
    final content = tester.getRect(find.byIcon(Icons.circle)).expandToInclude(
      tester.getRect(find.text('Ready to receive')));
    expect(content.center.dx, closeTo(bounds.center.dx, 1));
  });
}
