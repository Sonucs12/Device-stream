import 'package:device_stream/core/playback_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unknown metadata starts at the balanced limit', () {
    expect(playbackCacheMiB(audio: false, memoryCapMiB: 64), 32);
  });

  test('720p normally uses the balanced limit', () {
    expect(playbackCacheMiB(
      audio: false, memoryCapMiB: 64, width: 1280, height: 720,
    ), 32);
  });

  test('4K uses more cache only when the device has sufficient memory', () {
    for (final cap in [16, 32, 64]) {
      expect(playbackCacheMiB(
        audio: false, memoryCapMiB: cap, width: 3840, height: 2160,
      ), cap);
    }
  });

  test('high bitrate is considered independently of resolution', () {
    expect(playbackCacheMiB(
      audio: false, memoryCapMiB: 64, width: 1280, height: 720,
      fileBytes: 400000000, duration: const Duration(seconds: 100),
    ), 64);
  });

  test('audio keeps a small cache', () {
    expect(playbackCacheMiB(audio: true, memoryCapMiB: 64), 16);
  });

  test('memory pressure takes priority over resolution', () {
    expect(playbackCacheMiB(
      audio: false, memoryCapMiB: 16, width: 3840, height: 2160,
      fileBytes: 400000000, duration: const Duration(seconds: 100),
    ), 16);
  });
}
