import 'package:device_stream/ui/widgets/send_files_card.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('external drag artwork preserves both selected rows and the plus button', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SelectedSendFiles(
      paths: const ['first.pdf', 'second.pdf'], enabled: true,
      onAdd: () {}, onRemove: (_) {}, externalDragging: true,
    ))));
    expect(find.byKey(const ValueKey('selected-files-drop-preview')), findsOneWidget);
    expect(find.text('first.pdf'), findsOneWidget);
    expect(find.text('second.pdf'), findsOneWidget);
    expect(find.byTooltip('Add files'), findsOneWidget);
    expect(find.byType(DropTarget), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected list retains plus and enables dropping when a drop handler is supplied', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SelectedSendFiles(
      paths: const ['notes.pdf'], enabled: true, onAdd: () {},
      onRemove: (_) {}, onDrop: (_) async {},
    ))));
    expect(find.byType(DropTarget), findsOneWidget);
    expect(find.descendant(of: find.byType(DropTarget), matching: find.text('notes.pdf')), findsOneWidget);
    expect(find.descendant(of: find.byType(DropTarget), matching: find.byTooltip('Add files')), findsOneWidget);
    final target = tester.widget<DropTarget>(find.byType(DropTarget));
    expect(target.onDragDone, isNotNull);
    expect(target.onDragEntered, isNotNull);
    expect(target.onDragExited, isNotNull);
    expect(find.byKey(const ValueKey('selected-files-drop-preview')), findsNothing);
  });

  testWidgets('selected files truncate and remove individually; plus adds files', (tester) async {
    final paths = ['very_long_video_filename_that_should_not_wrap_at_all.mp4', 'notes.pdf'];
    var added = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SizedBox(
      width: 320,
      child: StatefulBuilder(builder: (context, setState) => SelectedSendFiles(
        paths: paths, enabled: true, onAdd: () => added++,
        onRemove: (path) => setState(() => paths.remove(path)),
      )),
    )))));
    final title = tester.widget<Text>(find.text(paths.first));
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
    await tester.tap(find.byTooltip('Add files'));
    expect(added, 1);
    await tester.tap(find.byTooltip('Remove file').first);
    await tester.pumpAndSettle();
    expect(find.text('notes.pdf'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
