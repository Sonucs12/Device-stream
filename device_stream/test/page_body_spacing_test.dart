import 'package:device_stream/ui/widgets/page_body.dart';
import 'package:device_stream/ui/widgets/section_card.dart';
import 'package:device_stream/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shared page header and card gaps match Ecosystem', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark),
      home: const Scaffold(body: PageBody(title: 'Page', children: [
        SectionCard(icon: Icons.wifi, title: 'First', children: []),
        SectionCard(icon: Icons.bluetooth, title: 'Second', children: []),
      ]))));
    final cards = find.byType(Card);
    final heading = tester.getRect(find.text('Page'));
    final first = tester.getRect(cards.first);
    final second = tester.getRect(cards.last);
    expect(first.top - heading.bottom, PageBody.headerGap);
    expect(second.top - first.bottom, PageBody.cardGap);
    expect(PageBody.headerGap, 16);
    expect(PageBody.cardGap, 6);
  });
}
