import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as image;

import '../core/capture_profile.dart';

/// Capture the primary Windows display only, after explicit local consent.
/// Each capture/encode runs off the UI isolate. No files, shell, or cloud API.
class WindowsScreenCapture {
  WindowsScreenCapture({required this.onFrame, required this.onStopped,
    required this.canSend, Future<Uint8List?> Function()? capture})
    : _custom = capture;

  final void Function(Uint8List) onFrame;
  final void Function() onStopped;
  final bool Function() canSend;
  final Future<Uint8List?> Function()? _custom;
  CaptureProfile _profile = CaptureProfile.of(CaptureProfile.start);

  /// Frame rate, size and quality follow how well the viewer keeps up.
  void tune(CaptureProfile profile) => _profile = profile;
  int _epoch = 0;
  bool _running = false;
  bool _starting = false;
  Timer? _timer;
  Future<Uint8List?>? _work;
  int _failures = 0;

  Future<Uint8List?> _capture() {
    final custom = _custom;
    if (custom != null) return custom();
    final side = _profile.maxSide, quality = _profile.quality;
    return Isolate.run(() => _capturePrimary(side, quality));
  }

  Future<Uint8List?> _read() async {
    try { return await (_work ??= _capture().whenComplete(() => _work = null)); }
    catch (_) { return null; }
  }

  Future<bool> start() async {
    if (_running || _starting) return false;
    final epoch = ++_epoch;
    _starting = true;
    final first = await _read();
    if (epoch != _epoch) return false;
    _starting = false;
    if (first == null) return false;
    _running = true;
    _failures = 0;
    // The controller sets sharing before the first frame is delivered.
    _schedule(epoch);
    return true;
  }

  // [spent] is how long the last capture took, so the rate stays steady
  // instead of waiting a full interval on top of the work.
  void _schedule(int epoch, [Duration spent = Duration.zero]) {
    if (!_running || epoch != _epoch) return;
    final wait = _profile.interval - spent;
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () async {
      if (!_running || epoch != _epoch) return;
      var took = Duration.zero;
      if (canSend()) {
        final watch = Stopwatch()..start();
        final bytes = await _read();
        took = watch.elapsed;
        if (!_running || epoch != _epoch) return;
        if (bytes != null) {
          _failures = 0;
          onFrame(bytes);
        } else if (++_failures >= 5) {
          await stop();
          onStopped();
          return;
        }
      }
      _schedule(epoch, took);
    });
  }

  Future<void> stop() async {
    ++_epoch;
    _starting = false;
    _running = false;
    _timer?.cancel();
    _timer = null;
    // A late frame is discarded by its epoch; allow the native call to finish
    // and release its GDI objects before another session can capture.
    try { await _work; } catch (_) {}
  }
}

Uint8List? _capturePrimary(int maxSide, int quality) {
  if (!Platform.isWindows) return null;
  final user = DynamicLibrary.open('user32.dll');
  final gdi = DynamicLibrary.open('gdi32.dll');
  final metric = user.lookupFunction<Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
  final getDC = user.lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('GetDC');
  final releaseDC = user.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Void>), int Function(Pointer<Void>, Pointer<Void>)>('ReleaseDC');
  final createDC = gdi.lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('CreateCompatibleDC');
  final deleteDC = gdi.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('DeleteDC');
  final createDib = gdi.lookupFunction<
    Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Uint32, Pointer<Pointer<Void>>, Pointer<Void>, Uint32),
    Pointer<Void> Function(Pointer<Void>, Pointer<Void>, int, Pointer<Pointer<Void>>, Pointer<Void>, int)>('CreateDIBSection');
  final select = gdi.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>), Pointer<Void> Function(Pointer<Void>, Pointer<Void>)>('SelectObject');
  final deleteObject = gdi.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('DeleteObject');
  final stretchMode = gdi.lookupFunction<Int32 Function(Pointer<Void>, Int32), int Function(Pointer<Void>, int)>('SetStretchBltMode');
  final stretch = gdi.lookupFunction<
    Int32 Function(Pointer<Void>, Int32, Int32, Int32, Int32, Pointer<Void>, Int32, Int32, Int32, Int32, Uint32),
    int Function(Pointer<Void>, int, int, int, int, Pointer<Void>, int, int, int, int, int)>('StretchBlt');
  final sourceW = metric(0), sourceH = metric(1);
  if (sourceW <= 0 || sourceH <= 0) return null;
  final scale = math.min(1.0, maxSide / math.max(sourceW, sourceH));
  final width = math.max(2, (sourceW * scale).round());
  final height = math.max(2, (sourceH * scale).round());
  final dc = getDC(nullptr);
  if (dc == nullptr) return null;
  Pointer<Void> memory = nullptr, bitmap = nullptr, previous = nullptr;
  final info = calloc<Uint8>(40);
  final bits = calloc<Pointer<Void>>();
  try {
    memory = createDC(dc);
    if (memory == nullptr) return null;
    final header = ByteData.sublistView(info.asTypedList(40));
    header.setUint32(0, 40, Endian.little);
    header.setInt32(4, width, Endian.little);
    header.setInt32(8, -height, Endian.little); // top-down 32-bit BGRX
    header.setUint16(12, 1, Endian.little);
    header.setUint16(14, 32, Endian.little);
    bitmap = createDib(dc, info.cast<Void>(), 0, bits, nullptr, 0);
    if (bitmap == nullptr || bits.value == nullptr) return null;
    previous = select(memory, bitmap);
    if (previous == nullptr || previous.address == -1 || previous.address == 0xFFFFFFFFFFFFFFFF) return null;
    // HALFTONE improves text when reducing the desktop size.
    stretchMode(memory, 4);
    if (stretch(memory, 0, 0, width, height, dc, 0, 0, sourceW, sourceH, 0x00CC0020) == 0) return null;
    final flush = gdi.lookupFunction<Int32 Function(), int Function()>('GdiFlush');
    flush();
    final bytes = Uint8List.fromList(bits.value.cast<Uint8>().asTypedList(width * height * 4));
    return encodeWindowsScreenFrame(bytes, width, height, quality: quality);
  } finally {
    if (memory != nullptr && previous != nullptr && previous.address != -1 &&
        previous.address != 0xFFFFFFFFFFFFFFFF) select(memory, previous);
    if (bitmap != nullptr) deleteObject(bitmap);
    if (memory != nullptr) deleteDC(memory);
    releaseDC(nullptr, dc);
    calloc.free(bits);
    calloc.free(info);
  }
}

/// GDI supplies BGRX (the fourth byte is undefined). Strip it before JPEG.
Uint8List? encodeWindowsScreenFrame(Uint8List bgra, int width, int height, {int quality = 55}) {
  if (width <= 0 || height <= 0 || width > CaptureProfile.maxCaptureSide || height > CaptureProfile.maxCaptureSide ||
      bgra.length != width * height * 4) return null;
  final rgb = Uint8List(width * height * 3);
  for (int src = 0, dst = 0; src < bgra.length; src += 4) {
    rgb[dst++] = bgra[src + 2];
    rgb[dst++] = bgra[src + 1];
    rgb[dst++] = bgra[src];
  }
  final frame = image.Image.fromBytes(width: width, height: height, bytes: rgb.buffer,
    numChannels: 3, order: image.ChannelOrder.rgb);
  final chroma = quality >= 80 ? image.JpegChroma.yuv444 : image.JpegChroma.yuv420;
  final jpg = image.encodeJpg(frame, quality: quality, chroma: chroma);
  if (jpg.length <= 2 * 1024 * 1024) return jpg;
  // Keep the existing transport limit even for unusually detailed frames.
  final smaller = image.encodeJpg(frame, quality: (quality - 15).clamp(40, 90), chroma: image.JpegChroma.yuv420);
  return smaller.length <= 2 * 1024 * 1024 ? smaller : null;
}
