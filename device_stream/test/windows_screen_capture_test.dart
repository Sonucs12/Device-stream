import 'dart:typed_data';
import 'package:device_stream/services/windows_screen_capture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

void main() {
  test('GDI BGRX converts to bounded JPEG without relying on alpha', () {
    final pixels = Uint8List.fromList(List.generate(16 * 16, (_) => [0, 0, 255, 0]).expand((x) => x).toList());
    final jpg = encodeWindowsScreenFrame(pixels, 16, 16)!;
    final decoded = image.decodeJpg(jpg)!;
    expect(decoded.width, 16);
    expect(decoded.height, 16);
    expect(decoded.getPixel(0, 0).r, greaterThan(200));
    expect(decoded.getPixel(0, 0).b, lessThan(30));
    expect(encodeWindowsScreenFrame(pixels, 1921, 16), isNull);
  });

  test('Full HD frames preserve pixel dimensions within the transport cap', () {
    final pixels = Uint8List(1920 * 1080 * 4)..fillRange(0, 1920 * 1080 * 4, 128);
    final jpg = encodeWindowsScreenFrame(pixels, 1920, 1080, quality: 85)!;
    expect(jpg.length, lessThanOrEqualTo(2 * 1024 * 1024));
    final decoded = image.decodeJpg(jpg)!;
    expect(decoded.width, 1920);
    expect(decoded.height, 1080);
  });

  test('capture failure never starts a session', () async {
    final capture = WindowsScreenCapture(onFrame: (_) => fail('unexpected frame'),
      onStopped: () {}, canSend: () => true, capture: () async => null);
    expect(await capture.start(), isFalse);
    await capture.stop();
  });
}
