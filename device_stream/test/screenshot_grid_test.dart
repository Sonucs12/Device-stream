import 'dart:io';

import 'package:device_stream/controllers/ecosystem_controller.dart';
import 'package:device_stream/ui/widgets/screenshot_grid.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    expect(thumbnail.fit, BoxFit.cover);
    expect(thumbnail.image, isA<ResizeImage>());
    final tile = find.byKey(const ValueKey('one'));
    final material = tester.widget<Material>(find.descendant(of: tile, matching: find.byType(Material)).first);
    expect((material.shape! as RoundedRectangleBorder).side.style, BorderStyle.solid);
    expect((material.shape! as RoundedRectangleBorder).side.width, 1);
    expect(material.clipBehavior, Clip.antiAlias);
    await tester.tap(find.byKey(const ValueKey('one')));
    await tester.pumpAndSettle();
    final menuThumbnail = tester.widget<Image>(find.byKey(const ValueKey('screenshot-menu-thumbnail')));
    expect(menuThumbnail.image, isA<ResizeImage>());
    final provider = menuThumbnail.image as ResizeImage;
    expect((provider.imageProvider as FileImage).file.path, item.file!.path);
    expect(menuThumbnail.fit, BoxFit.cover);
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
