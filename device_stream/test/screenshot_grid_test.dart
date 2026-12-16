import 'dart:io';

import 'package:device_stream/controllers/ecosystem_controller.dart';
import 'package:device_stream/ui/widgets/screenshot_grid.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('only sent screenshots offer removal in the shared action sheet', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final sent = EcosystemItem('sent', EcosystemKind.screenshot, 'Sent.png', 'PC', DateTime(2026), sent: true);
    final received = EcosystemItem('received', EcosystemKind.screenshot, 'Received.png', 'Phone', DateTime(2026));
    EcosystemItem? removed;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ScreenshotGrid(
      items: [sent, received], onSave: (_) async {},
      onRemove: (item) async { removed = item; },
    ))));
    await tester.tap(find.byKey(const ValueKey('received')));
    await tester.pumpAndSettle();
    expect(find.text('Remove screenshot'), findsNothing);
    Navigator.of(tester.element(find.text('View'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sent')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove screenshot'));
    await tester.pumpAndSettle();
    expect(removed, same(sent));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows uses four columns with fit thumbnails and no grid border', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
      width: 760,
      child: ScreenshotGrid(items: [
        for (var i = 0; i < 4; i++)
          EcosystemItem('$i', EcosystemKind.screenshot, 'Image $i', 'PC', DateTime(2026),
            file: File('missing-test-screenshot.png')),
      ], onSave: (_) async {}),
    ))));
    await tester.pumpAndSettle();
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect((grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount).crossAxisCount, 4);
    for (final image in tester.widgetList<Image>(find.byType(Image))) {
      expect(image.fit, BoxFit.contain);
      expect(image.image, isA<ResizeImage>());
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow Android grid has two square thumbnails and full original preview', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(280, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final item = EcosystemItem('one', EcosystemKind.screenshot, 'Screenshot.png', 'PC', DateTime(2026),
      file: File('missing-test-screenshot.png'));
    final second = EcosystemItem('two', EcosystemKind.screenshot, 'Other.png', 'PC', DateTime(2026));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ScreenshotGrid(
      items: [item, second], onSave: (_) async {},
    ))));
    await tester.pumpAndSettle();
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
    expect(delegate.childAspectRatio, 1);
    expect(delegate.mainAxisExtent, isNull);
    final thumbnail = tester.widget<Image>(find.byType(Image));
    expect(thumbnail.fit, BoxFit.contain);
    expect(thumbnail.image, isA<ResizeImage>());
    final gridProvider = thumbnail.image as ResizeImage;
    expect(gridProvider.width, 360);
    expect(gridProvider.height, 360);
    expect(gridProvider.policy, ResizeImagePolicy.fit);
    final tile = find.byKey(const ValueKey('one'));
    final material = tester.widget<Material>(find.descendant(of: tile, matching: find.byType(Material)).first);
    expect((material.shape! as RoundedRectangleBorder).side, BorderSide.none);
    expect(material.clipBehavior, Clip.antiAlias);
    await tester.tap(find.byKey(const ValueKey('one')));
    await tester.pumpAndSettle();
    final menuThumbnail = tester.widget<Image>(find.byKey(const ValueKey('screenshot-menu-thumbnail')));
    expect(menuThumbnail.image, isA<ResizeImage>());
    final provider = menuThumbnail.image as ResizeImage;
    expect((provider.imageProvider as FileImage).file.path, item.file!.path);
    expect(menuThumbnail.fit, BoxFit.contain);
    expect(provider.width, 144);
    expect(provider.height, 144);
    expect(provider.policy, ResizeImagePolicy.fit);
    final frame = tester.widget<Container>(find.ancestor(
      of: find.byKey(const ValueKey('screenshot-menu-thumbnail')),
      matching: find.byWidgetPredicate((w) => w is Container && w.foregroundDecoration is BoxDecoration),
    ).first);
    expect((frame.foregroundDecoration! as BoxDecoration).border, isNotNull);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    final preview = tester.widget<Image>(find.descendant(of: find.byType(Dialog), matching: find.byType(Image)));
    expect(preview.image, isA<FileImage>());
    expect(preview.fit, BoxFit.contain);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
