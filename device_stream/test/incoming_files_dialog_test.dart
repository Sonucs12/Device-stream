import 'package:device_stream/models/remote_entry.dart';
import 'package:device_stream/ui/widgets/incoming_files_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final sharing in [false, true]) {
    testWidgets('shared review scrolls without insets or separators (sharing: $sharing)', (tester) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final allowed = ValueNotifier(true);
      addTearDown(allowed.dispose);
      final files = List.generate(30, (i) => RemoteEntry(
        name: 'File $i.pdf', path: 'file$i', isDirectory: false, size: 100));
      IncomingFilesDecision? decision;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(child: const Text('Open'), onPressed: () async {
          decision = await showDialog<IncomingFilesDecision>(context: context,
            builder: (_) => IncomingFilesDialog(sender: 'PC', files: files,
              hasFolders: false, downloadsAllowed: allowed, sharing: sharing));
        }),
      ))));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(Divider), findsNothing);
      expect(find.text('Select all'), sharing ? findsNothing : findsOneWidget);
      final bar = tester.widget<RawScrollbar>(find.byType(RawScrollbar));
      expect(bar.crossAxisMargin, 0);
      expect(bar.mainAxisMargin, 0);
      expect(tester.widget<ListView>(find.byType(ListView)).padding, EdgeInsets.zero);
      final accept = find.text(sharing ? 'Accept' : 'Accept (30)');
      final position = tester.getCenter(accept);
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(tester.getCenter(accept), position);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(decision, isNull);
      expect(find.byType(IncomingFilesDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
