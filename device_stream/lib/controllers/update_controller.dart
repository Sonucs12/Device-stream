import 'package:flutter/foundation.dart';

import '../services/android_bridge.dart';
import '../services/update_service.dart';
import 'settings_controller.dart';

enum UpdateStatus { idle, checking, current, available, downloading, failed }

class UpdateController extends ChangeNotifier {
  UpdateController(this._settings);

  final SettingsController _settings;
  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? update;
  double progress = 0;
  String? message;

  bool get busy =>
      status == UpdateStatus.checking || status == UpdateStatus.downloading;

  /// [quiet] is the check at startup, which shows nothing if it fails.
  Future<void> check({bool quiet = false}) async {
    if (busy || appBuild == 0) return;
    _set(UpdateStatus.checking);
    try {
      // Long enough for the spinner to be seen.
      final seen = Future<void>.delayed(
        Duration(milliseconds: quiet ? 0 : 800),
      );
      update = await findUpdate();
      await seen;
      _set(update == null ? UpdateStatus.current : UpdateStatus.available);
    } catch (_) {
      if (quiet) {
        _set(UpdateStatus.idle);
      } else {
        _set(UpdateStatus.failed, 'Could not check. Connect to the internet.');
      }
    }
  }

  Future<void> install() async {
    final next = update;
    if (next == null || busy) return;
    if (!_settings.value.mobileData && await AndroidBridge.onMobileData()) {
      _set(
        UpdateStatus.available,
        'Connect to Wi-Fi, or allow mobile data under Data use.',
      );
      return;
    }
    progress = 0;
    _set(UpdateStatus.downloading);
    try {
      final file = await downloadUpdate(
        next,
        (value) {
          progress = value;
          notifyListeners();
        },
        mobileData: _settings.value.mobileData,
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        final started = await AndroidBridge.installApk(file.path);
        _set(
          UpdateStatus.available,
          started
              ? 'Confirm the installation on screen.'
              : 'Allow installing from DeviceStream, then press Update again.',
        );
      } else {
        await installOnWindows(file);
      }
    } catch (e) {
      _set(UpdateStatus.failed, 'Update failed: $e');
    }
  }

  void _set(UpdateStatus next, [String? text]) {
    status = next;
    message = text;
    notifyListeners();
  }
}
