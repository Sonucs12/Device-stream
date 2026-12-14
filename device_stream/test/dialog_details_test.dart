import 'package:device_stream/ui/widgets/dialog_details.dart';
import 'package:device_stream/ui/widgets/receive_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
