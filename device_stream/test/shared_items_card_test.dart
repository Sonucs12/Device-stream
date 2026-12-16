import 'dart:io';

import 'package:device_stream/models/shared_item.dart';
import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/shared_items_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

void main() {
  test('share display captures folder and file kinds without exposing paths', () async {
    final root = await Directory.systemTemp.createTemp('share_display');
    addTearDown(() => root.delete(recursive: true));
    final folder = await Directory(p.join(root.path, 'Movies')).create();
    final file = await File(p.join(root.path, 'Notes.pdf')).writeAsString('test');
    final defaultItems = await SharedItem.describe(folder.path, const []);
    expect(defaultItems.single.name, 'Movies');
    expect(defaultItems.single.isDirectory, isTrue);
    final items = await SharedItem.describe('', [folder.path, file.path]);
    expect(items.map((item) => item.name), ['Movies', 'Notes.pdf']);
    expect(items.map((item) => item.isDirectory), [true, false]);
  });

  for (final brightness in Brightness.values) {
    testWidgets('shared item card uses muted label and bold names in $brightness', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(brightness),
        home: const Scaffold(body: SharedItemsCard(label: 'Default share', items: [
          SharedItem('Movies', isDirectory: true),
          SharedItem('Notes.pdf', isDirectory: false),
        ]))));
      final label = tester.widget<Text>(find.text('Default share'));
      final name = tester.widget<Text>(find.text('Movies'));
      expect(label.style?.color, appTheme(brightness).colorScheme.onSurfaceVariant);
      expect(name.style?.fontWeight, FontWeight.w700);
      expect(name.style?.color, appTheme(brightness).colorScheme.onSurface);
      expect(find.byIcon(LucideIcons.folder), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
