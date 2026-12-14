import 'package:device_stream/models/remote_entry.dart';
import 'package:device_stream/ui/widgets/remote_file_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const entry = RemoteEntry(
    name: 'Movie.mp4', path: 'Movie.mp4', isDirectory: false, size: 4096,
  );

  Future<void> mount(WidgetTester tester, {
    required bool desktop,
    required bool allowOpen,
    required VoidCallback onOpen,
    required VoidCallback onSelect,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) => Center(
          child: TextButton(
            onPressed: () => showRemoteFileMenu(
              context, entry: entry, allowOpen: allowOpen,
              onOpen: () async { onOpen(); },
              onSelect: onSelect,
              position: desktop ? const Offset(200, 150) : null,
            ),
            child: const Text('File options'),
          ),
        )),
      ),
    ));
    await tester.tap(find.text('File options'));
    await tester.pumpAndSettle();
  }

  testWidgets('Windows file menu displays metadata and opens the selected file', (tester) async {
    var opened = false;
    await mount(tester, desktop: true, allowOpen: true,
      onOpen: () => opened = true, onSelect: () {});
    expect(find.text('Movie.mp4'), findsOneWidget);
    expect(find.text('Select file'), findsOneWidget);
    await tester.tap(find.text('Open in default app'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('touch sheet keeps restricted opening hidden and supports selection', (tester) async {
    var selected = false;
    await mount(tester, desktop: false, allowOpen: false,
      onOpen: () => fail('Restricted action must not run'),
      onSelect: () => selected = true);
    expect(find.text('Movie.mp4'), findsOneWidget);
    expect(find.text('Open in default app'), findsNothing);
    await tester.tap(find.text('Select file'));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
    expect(tester.takeException(), isNull);
  });
}
