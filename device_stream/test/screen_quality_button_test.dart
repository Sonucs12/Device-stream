import 'package:device_stream/controllers/screen_share_controller.dart';
import 'package:device_stream/core/capture_profile.dart';
import 'package:device_stream/ui/widgets/screen_quality_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shared quality sheet switches between exclusive High and Low choices', (tester) async {
    final controller = ScreenShareController(canShare: true,
      connected: () => true, peerName: () => 'PC', sendText: (_) {},
      sendBinary: (_) {}, startCapture: () async => true,
      stopCapture: () async {});
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: ScreenQualityButton(controller: controller)))));
    await tester.tap(find.byTooltip('Streaming quality'));
    await tester.pumpAndSettle();
    final high = find.byKey(const ValueKey('screen-quality-high'));
    final low = find.byKey(const ValueKey('screen-quality-low'));
    expect(tester.widget<ListTile>(high).selected, isTrue);
    expect(tester.widget<ListTile>(low).selected, isFalse);
    await tester.tap(low);
    await tester.pumpAndSettle();
    expect(controller.quality.value, ScreenQuality.low);
    expect(tester.widget<ListTile>(high).selected, isFalse);
    expect(tester.widget<ListTile>(low).selected, isTrue);
    await tester.tap(high);
    await tester.pumpAndSettle();
    expect(controller.quality.value, ScreenQuality.high);
    expect(tester.widget<ListTile>(high).selected, isTrue);
    expect(tester.widget<ListTile>(low).selected, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
