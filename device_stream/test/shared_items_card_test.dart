import 'dart:io';

import 'package:device_stream/models/shared_item.dart';
import 'package:device_stream/host/path_guard.dart';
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
    final defaultItems = (await PathGuard.folder(folder.path)).displayItems;
    expect(defaultItems.single.name, 'Movies');
    expect(defaultItems.single.isDirectory, isTrue);
    final items = (await PathGuard.files([folder.path, file.path, file.path])).displayItems;
    expect(items.map((item) => item.name), ['Movies', 'Notes.pdf']);
    expect(items.map((item) => item.isDirectory), [true, false]);
    final other = await Directory(p.join(root.path, 'Other')).create();
    final second = await File(p.join(other.path, 'Notes.pdf')).writeAsString('test');
    final aliases = (await PathGuard.files([file.path, second.path])).displayItems;
    expect(aliases.map((item) => item.name), ['Notes.pdf', 'Notes (2).pdf']);
  });

  for (final brightness in Brightness.values) {
    testWidgets('shared item card uses muted label and regular list filenames in $brightness', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(brightness),
        home: const Scaffold(body: SharedItemsCard(label: 'Default share', items: [
          SharedItem('Movies', isDirectory: true),
          SharedItem('Notes.pdf', isDirectory: false),
        ]))));
      final label = tester.widget<Text>(find.text('Default share'));
      final name = tester.widget<Text>(find.text('Movies'));
      final pdf = tester.widget<Text>(find.text('Notes.pdf'));
      expect(label.style?.color, appTheme(brightness).colorScheme.onSurfaceVariant);
      expect(label.style?.fontWeight, FontWeight.w600);
      // MaterialApp resolves missing typography fields against its runtime theme.
      final listStyle = Theme.of(tester.element(find.text('Notes.pdf'))).textTheme.bodyLarge;
      expect(name.style?.fontWeight ?? FontWeight.normal, listStyle?.fontWeight ?? FontWeight.normal);
      expect(pdf.style?.fontWeight ?? FontWeight.normal, listStyle?.fontWeight ?? FontWeight.normal);
      expect(pdf.style?.fontWeight ?? FontWeight.normal, FontWeight.normal);
      expect(pdf.style?.fontSize, listStyle?.fontSize);
      expect(pdf.style?.letterSpacing, listStyle?.letterSpacing);
      expect(name.style?.color, appTheme(brightness).colorScheme.onSurface);
      expect(find.byIcon(LucideIcons.folder), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
