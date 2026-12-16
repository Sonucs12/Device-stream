import 'package:device_stream/ui/widgets/send_files_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
