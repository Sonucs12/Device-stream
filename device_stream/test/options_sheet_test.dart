import 'package:device_stream/ui/widgets/dialog_details.dart';
import 'package:device_stream/ui/widgets/options_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('share choices use shared heading and filled colored icons', (tester) async {
    String? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          selected = await showOptions<String>(context,
            title: 'Choose what to share',
            headingIcon: Icons.folder_open,
            options: const [
              Option('files', 'Select files', icon: Icons.insert_drive_file, iconColor: Colors.blue),
              Option('folder', 'Select folder', icon: Icons.folder, iconColor: Colors.amber),
            ]);
        },
        child: const Text('Select'),
      ),
    ))));
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.byType(DialogHeading), findsOneWidget);
    final heading = tester.widget<Text>(find.text('Choose what to share'));
    expect(heading.style?.fontWeight, FontWeight.w700);
    expect(heading.textAlign, TextAlign.start);
    expect(tester.widget<Icon>(find.byIcon(Icons.insert_drive_file)).color, Colors.blue);
    expect(tester.widget<Icon>(find.byIcon(Icons.folder)).color, Colors.amber);
    await tester.tap(find.text('Select folder'));
    await tester.pumpAndSettle();
    expect(selected, 'folder');
  });
}
