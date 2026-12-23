import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Talks to the native Android code. Does nothing on other platforms.
class AndroidBridge {
  AndroidBridge._();

  static const _channel = MethodChannel('devicestream/android');
  static const _pairingChannel = MethodChannel('devicestream/pairing_notifications');
  static bool get supportsPairingNotifications => Platform.isAndroid;

  static void onPairingDecision(void Function(String, bool)? handler) {
    if (!Platform.isAndroid) return;
    _pairingChannel.setMethodCallHandler(handler == null ? null : (call) async {
      final args = call.arguments;
      if (call.method == 'decision' && args is Map && args['token'] is String && args['allow'] is bool) {
        handler(args['token'] as String, args['allow'] as bool);
      }
    });
  }

  static Future<void> showPairingNotification(int id, String token, String name,
      String code, String description) => _invoke('pairingNotification', {
        'id': id, 'token': token, 'name': name, 'code': code, 'description': description,
      });

  static const _installerChannel = MethodChannel('devicestream/install_status');

  static void onInstallerStatus(void Function(String)? handler) {
    if (!Platform.isAndroid) return;
    _installerChannel.setMethodCallHandler(handler == null ? null : (call) async {
      if (call.method == 'status' && call.arguments is String) {
        handler(call.arguments as String);
      }
    });
  }

  /// Called when "Stop sharing" is pressed in the notification.
  static void onStopRequested(Future<void> Function() handler) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stopRequested') await handler();
    });
  }

  static Future<void> requestNotifications() async {
    if (!Platform.isAndroid) return;
    try {
      await Permission.notification.request();
    } on PlatformException {
      // Another permission question is open. Ask again next time.
    }
  }

  /// Keeps the app running in the background, with a notification saying why.
  static Future<void> startService({
    required String title,
    required String text,
    required bool stoppable,
  }) =>
      _invoke('startService', {
        'title': title,
        'text': text,
        'stoppable': stoppable,
      });

  static Future<void> stopService() => _invoke('stopService');

  /// With [progress] (0 to 100) it is a silent progress notification.
  static Future<void> notify(
    int id,
    String title,
    String text, {
    int? progress,
  }) =>
      _invoke('notify', {
        'id': id,
        'title': title,
        'text': text,
        'progress': progress,
      });

  static Future<void> cancelNotification(int id) =>
      _invoke('cancelNotification', id);

  /// Open a saved file; return false if no app can handle it.
  static Future<bool> openFile(String path) async =>
      await _query<bool>('openFile', path) ?? false;

  static Future<bool> onMobileData() async =>
      await _query<bool>('onMobileData') ?? false;


  /// Conservative forward-cache allowance in MiB, not total player RAM.
  static Future<int> playbackCacheCap() async {
    if (!Platform.isAndroid) return 32;
    try {
      return await _query<int>('playbackCacheCap') ?? 32;
    } catch (_) {
      return 32;
    }
  }

  /// Screen brightness and media volume, from 0 to 1.
  static Future<double?> brightness() => _query<double>('getBrightness');

  /// A negative value hands brightness back to the system.
  static Future<void> setBrightness(double value) =>
      _invoke('setBrightness', value);

  /// "auto" turns with the sensor even when Android's rotation is locked,
  /// "locked" keeps the current direction, "landscape" and "portrait" turn the
  /// phone once, and "default" hands control back to the system.
  static Future<void> setOrientation(String mode) =>
      _invoke('setOrientation', mode);

  static Future<double?> volume() => _query<double>('getVolume');

  static Future<void> setVolume(double value) => _invoke('setVolume', value);

  /// Paths of the files chosen in Android's file chooser.
  static Future<List<String>> pickFiles(String mimeType) async {
    final paths = await _query<List<Object?>>('pickFiles', mimeType);
    return paths?.cast<String>() ?? const [];
  }

  /// Returns the id of a download by Android's download manager.
  static Future<int?> startUpdateDownload(
    String url,
    String name,
  ) =>
      _query<int>('startUpdateDownload', {
        'url': url,
        'name': name,
      });

  /// Its "state", bytes "received" and "total", and saved "path".
  static Future<Map<Object?, Object?>?> updateDownload(int id) =>
      _query<Map<Object?, Object?>>('updateDownload', id);

  static Future<void> cancelUpdateDownload(int id) =>
      _invoke('cancelUpdateDownload', id);

  /// Opens a fixed MyStream project link in the system browser.
  static Future<bool> openProjectLink(String page) async =>
      await _query<bool>('openProjectLink', page) ?? false;

  static Future<bool> shareText(String text) async =>
      await _query<bool>('shareText', text) ?? false;

  /// Shares a saved file through the system chooser.
  static Future<bool> shareFile(String path) async =>
      await _query<bool>('shareFile', path) ?? false;

  static Future<bool> showInFolder(String path) async =>
      await _query<bool>('showInFolder', path) ?? false;

  /// Completes when the user returns from the system connection controls.
  static Future<bool> openConnectionSettings(String page) async =>
      await _query<bool>('openConnectionSettings', page) ?? false;

  /// [page] is "bluetooth", "tether" or "wifi".
  static Future<void> openSettings(String page) =>
      _invoke('openSettings', page);

  /// Resume installation after permission is granted in settings.
  static Future<bool> installApk(String path) async =>
      await _channel.invokeMethod<bool>('installApk', path) ?? false;

  static Future<void> preferWifi(bool enabled) =>
      _invoke('preferWifi', enabled);

  static Future<void> _invoke(String method, [Object? argument]) async {
    await _query<void>(method, argument);
  }

  static Future<T?> _query<T>(String method, [Object? argument]) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, argument);
    } on PlatformException {
      // Sharing and playback still work, only without this help.
      return null;
    }
  }
}
