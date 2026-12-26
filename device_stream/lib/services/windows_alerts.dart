import 'dart:io';

import 'package:flutter/services.dart';

/// The runner checks IsIconic at delivery time. Clicking a notification only
/// opens the relevant page. Consent stays with the live in-app request.
class WindowsAlerts {
  static const _channel = MethodChannel('devicestream/windows_alerts');

  static void onOpen(void Function(String)? open) {
    if (!Platform.isWindows) return;
    _channel.setMethodCallHandler(open == null ? null : (call) async {
      open(call.method);
    });
  }

  static Future<void> show(String message, {String page = 'restore'}) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>(page, message);
    } on MissingPluginException {
      // Older runners still have the in-app prompt.
    } on PlatformException {
      // Notification failure must never interrupt the request.
    }
  }
}
