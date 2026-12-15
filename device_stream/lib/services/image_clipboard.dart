import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';

/// Copies image pixels, not a path or filename. Only invoked by a user action.
Future<void> copyImageToWindowsClipboard(File file) async {
  if (!Platform.isWindows) throw UnsupportedError('Windows only');
  final owner = _foregroundAppWindow();
  if (await file.length() > 32 * 1024 * 1024) {
    throw const FormatException('Image exceeds clipboard size limit');
  }
  final encoded = await file.readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(encoded);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width * descriptor.height > 16000000) {
      throw const FormatException('Image exceeds clipboard pixel limit');
    }
    codec = await descriptor.instantiateCodec();
    image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (rgba == null || png == null) throw StateError('Image decode failed');
    await _copyPixels(
      owner, image.width, image.height,
      rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
    );
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

// Keep conversion and native clipboard work off the Flutter UI isolate.
Future<void> _copyPixels(int owner, int width, int height,
    Uint8List rgba, Uint8List png) =>
    Isolate.run(() => _writeClipboard(owner, encodeClipboardDib(width, height, rgba), png));

/// Packed 24-bit bottom-up DIB. Rows are DWORD aligned; Flutter rawRgba is
/// premultiplied, so flatten transparency onto white for legacy paste targets.
Uint8List encodeClipboardDib(int width, int height, Uint8List rgba) {
  if (width <= 0 || height <= 0 || width * height > 16000000 ||
      rgba.length != width * height * 4) {
    throw const FormatException('Invalid image dimensions');
  }
  final stride = (width * 3 + 3) & ~3;
  final result = Uint8List(40 + stride * height);
  final header = ByteData.sublistView(result);
  header.setUint32(0, 40, Endian.little);
  header.setInt32(4, width, Endian.little);
  header.setInt32(8, height, Endian.little);
  header.setUint16(12, 1, Endian.little);
  header.setUint16(14, 24, Endian.little);
  header.setUint32(20, stride * height, Endian.little);
  for (var y = 0; y < height; y++) {
    var source = y * width * 4;
    var target = 40 + (height - 1 - y) * stride;
    for (var x = 0; x < width; x++) {
      final background = 255 - rgba[source + 3];
      result[target++] = (rgba[source + 2] + background).clamp(0, 255).toInt();
      result[target++] = (rgba[source + 1] + background).clamp(0, 255).toInt();
      result[target++] = (rgba[source] + background).clamp(0, 255).toInt();
      source += 4;
    }
  }
  return result;
}

/// Use a window owned by this app, not NULL (which prevents SetClipboardData
/// after EmptyClipboard), and never take another application's window.
int _foregroundAppWindow() {
  final user = DynamicLibrary.open('user32.dll');
  final kernel = DynamicLibrary.open('kernel32.dll');
  final foreground = user.lookupFunction<Pointer<Void> Function(),
      Pointer<Void> Function()>('GetForegroundWindow')();
  final process = calloc<Uint32>();
  try {
    if (foreground == nullptr) throw StateError('No foreground window');
    user.lookupFunction<Uint32 Function(Pointer<Void>, Pointer<Uint32>),
        int Function(Pointer<Void>, Pointer<Uint32>)>('GetWindowThreadProcessId')(
      foreground, process,
    );
    final current = kernel.lookupFunction<Uint32 Function(),
        int Function()>('GetCurrentProcessId')();
    if (process.value != current) throw StateError('App is not active');
    return foreground.address;
  } finally {
    calloc.free(process);
  }
}

Future<void> _writeClipboard(int owner, Uint8List dib, Uint8List png) async {
  final user = DynamicLibrary.open('user32.dll');
  final kernel = DynamicLibrary.open('kernel32.dll');
  final allocate = kernel.lookupFunction<Pointer<Void> Function(Uint32, UintPtr),
      Pointer<Void> Function(int, int)>('GlobalAlloc');
  final lock = kernel.lookupFunction<Pointer<Void> Function(Pointer<Void>),
      Pointer<Void> Function(Pointer<Void>)>('GlobalLock');
  final unlock = kernel.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('GlobalUnlock');
  final free = kernel.lookupFunction<Pointer<Void> Function(Pointer<Void>),
      Pointer<Void> Function(Pointer<Void>)>('GlobalFree');
  final open = user.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('OpenClipboard');
  final empty = user.lookupFunction<Int32 Function(), int Function()>('EmptyClipboard');
  final close = user.lookupFunction<Int32 Function(), int Function()>('CloseClipboard');
  final set = user.lookupFunction<Pointer<Void> Function(Uint32, Pointer<Void>),
      Pointer<Void> Function(int, Pointer<Void>)>('SetClipboardData');
  final register = user.lookupFunction<Uint32 Function(Pointer<Utf16>),
      int Function(Pointer<Utf16>)>('RegisterClipboardFormatW');
  final formatName = 'PNG'.toNativeUtf16();
  int pngFormat;
  try {
    pngFormat = register(formatName);
  } finally {
    calloc.free(formatName);
  }
  Pointer<Void> allocateBytes(Uint8List bytes) {
    final handle = allocate(2, bytes.length); // GMEM_MOVEABLE
    if (handle == nullptr) throw StateError('Clipboard allocation failed');
    final ptr = lock(handle);
    if (ptr == nullptr) {
      free(handle);
      throw StateError('Clipboard lock failed');
    }
    try {
      ptr.cast<Uint8>().asTypedList(bytes.length).setAll(0, bytes);
    } finally {
      unlock(handle);
    }
    return handle;
  }
  Pointer<Void> bitmap = nullptr;
  Pointer<Void> pngHandle = nullptr;
  var opened = false;
  try {
    bitmap = allocateBytes(dib);
    if (pngFormat != 0) pngHandle = allocateBytes(png);
    for (var attempt = 0; attempt < 8; attempt++) {
      if (open(Pointer<Void>.fromAddress(owner)) != 0) {
        opened = true;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (!opened || empty() == 0) throw StateError('Clipboard is busy');
    // Publish full PNG first for alpha-aware programs, and CF_DIB for others.
    var copied = false;
    if (pngHandle != nullptr && set(pngFormat, pngHandle) != nullptr) {
      pngHandle = nullptr; // Windows owns the memory now.
      copied = true;
    }
    if (set(8, bitmap) != nullptr) { // CF_DIB
      bitmap = nullptr;
      copied = true;
    }
    if (!copied) throw StateError('Could not set clipboard image');
  } finally {
    if (opened) close();
    if (bitmap != nullptr) free(bitmap);
    if (pngHandle != nullptr) free(pngHandle);
  }
}
