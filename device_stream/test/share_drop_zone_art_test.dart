import 'package:device_stream/ui/widgets/share_drop_zone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tap-to-select zone keeps the shared file and folder artwork visible', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: ShareDropZone(
        enabled: true,
        onFiles: () async {},
        onFolder: () async {},
        onAll: () async {},
      ),
    ))));
    await tester.pumpAndSettle();
    final art = find.byKey(const ValueKey('drop-art'));
    expect(art, findsOneWidget);
    expect(tester.getSize(art), const Size(144, 94));
    expect(find.text('Tap to select files or folders'), findsOneWidget);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.text('Select files'), findsOneWidget);
    expect(find.text('Select folder'), findsOneWidget);
    expect(find.text('Share all phone files'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
