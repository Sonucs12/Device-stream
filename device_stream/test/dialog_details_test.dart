import 'dart:async';

import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/dialog_details.dart';
import 'package:flutter/foundation.dart';
import 'package:device_stream/ui/widgets/receive_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mobile dialogs use wider content without changing desktop insets',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    const contentKey = ValueKey('dialog-content');
    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      debugDefaultTargetPlatformOverride = platform;
      final theme = appTheme(Brightness.light);
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(platform),
        theme: theme,
        home: const Scaffold(
          body: Dialog(child: SizedBox(key: contentKey, width: 600, height: 80)),
        ),
      ));
      await tester.pumpAndSettle();
      final bounds = tester.getRect(find.byKey(contentKey));
      expect(bounds.width, platform == TargetPlatform.android ? 312 : 280);
      expect(bounds.left, platform == TargetPlatform.android ? 24 : 40);
      expect(tester.takeException(), isNull);
      // Dispose platform-specific widgets before changing the platform.
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('missing network shows only relevant instructions', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReceiveDialog(
            forFiles: true,
            addressLookup: ({bool allowVpn = false}) async => <String>[],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No network connection'), findsOneWidget);
    expect(find.text('Connect both devices to the same Wi-Fi network or hotspot.'),
        findsOneWidget);
    expect(find.text('Ask the other device to scan this QR code.'), findsNothing);
    expect(find.text('Preparing QR code…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel stops a pending verification and removes only its route', (tester) async {
    final connection = Completer<void>();
    var cancelled = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => withPairingVerification(context,
          deviceName: 'Laptop', code: '482916',
          connect: () => connection.future,
          onCancel: () { cancelled = true; connection.complete(); }),
        child: const Text('Connect'),
      ),
    ))));
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('482916'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(cancelled, isTrue);
    expect(find.byType(PairingVerificationDialog), findsNothing);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('verification code is bold and easy to identify', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: VerificationCodePanel(code: '482916')),
      ),
    );
    final pin = tester.widget<Text>(find.text('482916'));
    expect(pin.style?.fontSize, 32);
    expect(pin.style?.fontWeight, FontWeight.w700);
    expect(find.text('Verification code'), findsOneWidget);
  });

  testWidgets('shared verification dialog shows PIN while connecting and closes on completion', (tester) async {
    final connection = Completer<void>();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => withPairingVerification(context,
          deviceName: 'Laptop', code: '482916',
          connect: () => connection.future),
        child: const Text('Connect'),
      ),
    ))));
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(PairingVerificationDialog), findsOneWidget);
    expect(find.text('482916'), findsOneWidget);
    expect(find.text('Laptop'), findsOneWidget);
    connection.complete();
    await tester.pumpAndSettle();
    expect(find.byType(PairingVerificationDialog), findsNothing);
  });

}
