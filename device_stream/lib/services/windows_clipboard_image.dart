import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';

/// PNG or uncompressed DIB from the local Windows clipboard. No network access.
Future<Uint8List?> readWindowsClipboardImage() async {
  if (!Platform.isWindows) return null;
  final encoded = await Isolate.run(_read);
  if (encoded == null) return null;
  if (encoded.length >= 8 && encoded[0] == 137 && encoded[1] == 80) {
    return encoded.length <= 8 * 1024 * 1024 ? encoded : null;
  }
  final pixels = await Isolate.run(() => decodeClipboardDib(encoded));
  if (pixels == null) return null;
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels.bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = ui.ImageDescriptor.raw(buffer, width: pixels.width, height: pixels.height,
        pixelFormat: ui.PixelFormat.rgba8888);
    codec = await descriptor.instantiateCodec();
    image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null || data.lengthInBytes > 8 * 1024 * 1024) return null;
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

Uint8List? _read() {
  final user = DynamicLibrary.open('user32.dll');
  final kernel = DynamicLibrary.open('kernel32.dll');
  final open = user.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('OpenClipboard');
  final close = user.lookupFunction<Int32 Function(), int Function()>('CloseClipboard');
  final get = user.lookupFunction<Pointer<Void> Function(Uint32), Pointer<Void> Function(int)>('GetClipboardData');
  final size = kernel.lookupFunction<UintPtr Function(Pointer<Void>), int Function(Pointer<Void>)>('GlobalSize');
  final lock = kernel.lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('GlobalLock');
  final unlock = kernel.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('GlobalUnlock');
  final register = user.lookupFunction<Uint32 Function(Pointer<Utf16>), int Function(Pointer<Utf16>)>('RegisterClipboardFormatW');
  final label = 'PNG'.toNativeUtf16();
  int png;
  try { png = register(label); } finally { calloc.free(label); }
  if (open(nullptr) == 0) return null;
  try {
    for (final format in [if (png != 0) png, 8, 17]) {
      final handle = get(format);
      if (handle == nullptr) continue;
      final length = size(handle);
      if (length <= 0 || length > 64 * 1024 * 1024) continue;
      final memory = lock(handle);
      if (memory == nullptr) continue;
      try {
        final bytes = Uint8List.fromList(memory.cast<Uint8>().asTypedList(length));
        if (format == png && bytes.length >= 8 && bytes[0] == 137 && bytes[1] == 80 &&
            length <= 8 * 1024 * 1024) return bytes;
        if (format != png) return bytes;
      } finally { unlock(handle); }
    }
    return null;
  } finally { close(); }
}

/// Convert common Windows screenshot DIB formats to opaque RGBA.
({int width, int height, Uint8List bytes})? decodeClipboardDib(Uint8List dib) {
  if (dib.length < 40) return null;
  final data = ByteData.sublistView(dib);
  final header = data.getUint32(0, Endian.little);
  final width = data.getInt32(4, Endian.little);
  final signedHeight = data.getInt32(8, Endian.little);
  final height = signedHeight.abs();
  final bits = data.getUint16(14, Endian.little);
  final compression = data.getUint32(16, Endian.little);
  if (header < 40 || header > dib.length || width <= 0 || height <= 0 ||
      width * height > 16000000 || data.getUint16(12, Endian.little) != 1 ||
      (bits != 24 && bits != 32) || (compression != 0 && compression != 3)) return null;
  var offset = header;
  if (compression == 3) {
    if (bits != 32 || dib.length < 52 ||
        data.getUint32(40, Endian.little) != 0x00ff0000 ||
        data.getUint32(44, Endian.little) != 0x0000ff00 ||
        data.getUint32(48, Endian.little) != 0x000000ff) return null;
    if (header == 40) offset += 12;
  }
  final stride = ((width * bits + 31) ~/ 32) * 4;
  if (offset + stride * height > dib.length) return null;
  final rgba = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    var source = offset + (signedHeight > 0 ? height - 1 - y : y) * stride;
    var target = y * width * 4;
    for (var x = 0; x < width; x++) {
      rgba[target++] = dib[source + 2];
      rgba[target++] = dib[source + 1];
      rgba[target++] = dib[source];
      rgba[target++] = 255;
      source += bits ~/ 8;
    }
  }
  return (width: width, height: height, bytes: rgba);
}
