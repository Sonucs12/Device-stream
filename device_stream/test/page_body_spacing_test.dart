import 'package:device_stream/ui/widgets/page_body.dart';
import 'package:device_stream/ui/widgets/section_card.dart';
import 'package:device_stream/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('header and categories retain normal spacing; related cards use compact spacing', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark),
      home: const Scaffold(body: PageBody(title: 'Page', children: [
        SectionCard(icon: Icons.devices, title: 'Category', children: []),
        PageCardGroup(children: [
          SectionCard(icon: Icons.copy, title: 'Related first', children: []),
          SectionCard(icon: Icons.link, title: 'Related second', children: []),
        ]),
        SectionCard(icon: Icons.settings, title: 'Other category', children: []),
      ]))));
    final cards = find.byType(Card);
    expect(cards, findsNWidgets(4));
    final heading = tester.getRect(find.text('Page'));
    final first = tester.getRect(cards.at(0));
    final second = tester.getRect(cards.at(1));
    final third = tester.getRect(cards.at(2));
    final fourth = tester.getRect(cards.at(3));
    expect(first.top - heading.bottom, PageBody.headerGap);
    expect(second.top - first.bottom, PageBody.categoryGap);
    expect(third.top - second.bottom, PageBody.cardGap);
    expect(fourth.top - third.bottom, PageBody.categoryGap);
    expect(PageBody.headerGap, 16);
    expect(PageBody.categoryGap, 16);
    expect(PageBody.cardGap, 6);
    expect(tester.takeException(), isNull);
  });
}
