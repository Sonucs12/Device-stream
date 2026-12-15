import 'dart:io';

import 'package:device_stream/services/download_library.dart';
import 'package:device_stream/ui/widgets/saved_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('received file menu is centered and can locate the saved file',
      (tester) async {
    var located = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SavedTile(
          saved: SavedFile(File('example.txt'), 128, DateTime(2026)),
          onOpen: () {},
          onDelete: () {},
          onShare: () {},
          onShowInFolder: () => located = true,
        ),
      ),
    ));
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.contentPadding, const EdgeInsets.only(left: 8, right: 4));
    await tester.tap(find.byTooltip('File actions'));
    await tester.pumpAndSettle();
    for (final label in ['Open', 'Share', 'Locate file', 'Delete']) {
      expect(tester.widget<Text>(find.text(label)).textAlign, TextAlign.center);
    }
    await tester.tap(find.text('Locate file'));
    await tester.pumpAndSettle();
    expect(located, isTrue);
    expect(tester.takeException(), isNull);
  });
}
