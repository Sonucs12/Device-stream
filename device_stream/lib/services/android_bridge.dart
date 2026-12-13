import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Talks to the native Android code. Does nothing on other platforms.
class AndroidBridge {
  AndroidBridge._();

  static const _channel = MethodChannel('devicestream/android');

  /// Called when "Stop sharing" is pressed in the notification.
  static void onStopRequested(Future<void> Function() handler) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stopRequested') await handler();
    });
  }

  static Future<void> startSharing(String text) async {
    if (!Platform.isAndroid) return;
    await Permission.notification.request();
    await _channel.invokeMethod<void>('startSharing', text);
  }

  static Future<void> stopSharing() => _invoke('stopSharing');

  /// Returns false when Android first needs permission to install apps.
  static Future<bool> installApk(String path) async =>
      await _channel.invokeMethod<bool>('installApk', path) ?? false;

  static Future<void> preferWifi(bool enabled) =>
      _invoke('preferWifi', enabled);

  static Future<void> _invoke(String method, [Object? argument]) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>(method, argument);
    } on PlatformException {
      // Sharing and playback still work, only without this help.
    }
  }
}
