import 'dart:io';

import 'package:device_stream/services/download_library.dart';
import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/saved_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shared body typography is compact in both themes', () {
    for (final brightness in Brightness.values) {
      final text = appTheme(brightness).textTheme;
      expect(text.bodyLarge?.height, 1.25);
      expect(text.bodyMedium?.height, 1.2);
      expect(text.bodySmall?.height, 1.2);
    }
  });

  testWidgets('received file menu is start-aligned and can locate the saved file',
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
    expect(tile.minVerticalPadding, 4);
    expect(tile.minTileHeight, 56);
    expect(tile.horizontalTitleGap, 8);
    await tester.tap(find.byTooltip('File actions'));
    await tester.pumpAndSettle();
    for (final label in ['Open', 'Share', 'Locate file', 'Delete']) {
      expect(tester.widget<Text>(find.text(label)).textAlign, TextAlign.start);
    }
    await tester.tap(find.text('Locate file'));
    await tester.pumpAndSettle();
    expect(located, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('native file menu dismisses on outside tap and ancestor scroll',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          controller: controller,
          child: Column(
            children: [
              const SizedBox(height: 100, child: Text('Outside')),
              SavedTile(
                saved: SavedFile(File('example.txt'), 128, DateTime(2026)),
                onOpen: () {},
                onDelete: () {},
                onShowInFolder: () {},
              ),
              const SizedBox(height: 1500),
            ],
          ),
        ),
      ),
    ));
    await tester.tap(find.byTooltip('File actions'));
    await tester.pumpAndSettle();
    expect(find.text('Locate file'), findsOneWidget);
    await tester.tap(find.text('Outside'));
    await tester.pumpAndSettle();
    expect(find.text('Locate file'), findsNothing);

    await tester.tap(find.byTooltip('File actions'));
    await tester.pumpAndSettle();
    expect(find.text('Locate file'), findsOneWidget);
    controller.jumpTo(60);
    await tester.pumpAndSettle();
    expect(find.text('Locate file'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
