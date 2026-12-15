import 'dart:typed_data';
import 'package:device_stream/services/image_clipboard.dart';
import 'package:device_stream/services/windows_clipboard_image.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decodes Windows bottom-up clipboard bitmap', () {
    final rgba = Uint8List.fromList([255,0,0,255,0,0,255,255]);
    final dib = encodeClipboardDib(1, 2, rgba);
    final decoded = decodeClipboardDib(dib);
    expect(decoded?.width, 1);
    expect(decoded?.height, 2);
    expect(decoded?.bytes, rgba);
    expect(decodeClipboardDib(Uint8List(40)), isNull);
  });
}
