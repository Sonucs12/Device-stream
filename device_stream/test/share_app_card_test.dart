import 'package:device_stream/ui/widgets/qr_code.dart';
import 'package:device_stream/ui/widgets/share_app_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('download links target the latest published assets', () {
    expect(AppDownload.android.url,
      'https://github.com/Sonucs12/Device-stream/releases/latest/download/MyStream.apk');
    expect(AppDownload.windows.url,
      'https://github.com/Sonucs12/Device-stream/releases/latest/download/MyStream-Setup.exe');
  });

  for (final download in AppDownload.values) {
    testWidgets('${download.label} opens its share sheet', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ShareAppCard())));
      expect(find.text('Share app'), findsOneWidget);
      await tester.tap(find.text(download.label));
      await tester.pumpAndSettle();
      expect(find.text('Share for ${download.label}'), findsOneWidget);
      expect(tester.widget<QrCode>(find.byType(QrCode)).data, download.url);
      expect(find.text('Copy link'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
