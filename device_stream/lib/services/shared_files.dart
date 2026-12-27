import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Files shared into the app from another app (Android share sheet).
class SharedFiles {
  SharedFiles._();

  static const _channel = MethodChannel('devicestream/shared_files');

  /// Paths waiting to be added to Transfers. Transfers takes them and clears this.
  static final transferQueue = ValueNotifier<List<String>>(const []);

  /// Calls [handler] whenever a new share has been read.
  static void onAvailable(VoidCallback? handler) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(handler == null ? null : (call) async {
      if (call.method == 'available') handler();
    });
  }

  /// The next shared batch, or null when none is waiting.
  static Future<List<String>?> take() async {
    if (!Platform.isAndroid) return null;
    try {
      final paths = await _channel.invokeListMethod<String>('take');
      return paths == null || paths.isEmpty ? null : paths;
    } on PlatformException {
      return null;
    }
  }
}
