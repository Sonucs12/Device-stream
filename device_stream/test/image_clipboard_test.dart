import 'dart:typed_data';

import 'package:device_stream/services/image_clipboard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('clipboard DIB uses BGR, bottom-up rows, and DWORD padding', () {
    final dib = encodeClipboardDib(1, 2, Uint8List.fromList([
      255, 0, 0, 255, // red top
      0, 0, 255, 255, // blue bottom
    ]));
    final header = ByteData.sublistView(dib);
    expect(header.getUint32(0, Endian.little), 40);
    expect(header.getInt32(4, Endian.little), 1);
    expect(header.getInt32(8, Endian.little), 2);
    expect(header.getUint16(14, Endian.little), 24);
    expect(header.getUint32(20, Endian.little), 8);
    expect(dib.sublist(40), [255, 0, 0, 0, 0, 0, 255, 0]);
  });

  test('transparent pixel is composited onto white in legacy DIB', () {
    final dib = encodeClipboardDib(1, 1, Uint8List.fromList([0, 0, 0, 0]));
    expect(dib.sublist(40), [255, 255, 255, 0]);
  });

  test('invalid pixel buffer is rejected', () {
    expect(() => encodeClipboardDib(1, 1, Uint8List(3)), throwsFormatException);
  });
}
