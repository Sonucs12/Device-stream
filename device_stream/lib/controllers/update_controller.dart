import 'dart:io';

import 'package:flutter/foundation.dart';

import '../services/android_bridge.dart';
import '../services/update_service.dart';
import 'settings_controller.dart';

enum UpdateStatus {
  idle, checking, current, available, preparing, downloading, failed,
}

enum UpdateDataConsent { cancel, once, always }

typedef UpdateDownloader = Future<File> Function(
  UpdateInfo update,
  void Function(double) onProgress, {
  required bool mobileData,
});

class UpdateController extends ChangeNotifier {
  UpdateController(
    this._settings, {
    Future<bool> Function()? isMetered,
    UpdateDownloader? downloader,
  })  : _isMetered = isMetered ?? AndroidBridge.isUpdateNetworkMetered,
        _download = downloader ?? downloadUpdate;

  final SettingsController _settings;
  final Future<bool> Function() _isMetered;
  final UpdateDownloader _download;
  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? update;
  double progress = 0;
  String? message;

  bool get busy =>
      status == UpdateStatus.checking ||
      status == UpdateStatus.preparing ||
      status == UpdateStatus.downloading;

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

  Future<void> install({
    required Future<UpdateDataConsent> Function(UpdateInfo) confirmMobileData,
  }) async {
    final next = update;
    if (next == null || busy) return;
    _set(UpdateStatus.preparing);
    try {
      var allowData = _settings.value.mobileDataForUpdates;
      if (!allowData && await _isMetered()) {
        // Re-read after the async network check.
        allowData = _settings.value.mobileDataForUpdates;
        if (!allowData) {
          final consent = await confirmMobileData(next);
          if (consent == UpdateDataConsent.cancel) {
            _set(UpdateStatus.available);
            return;
          }
          allowData = true;
          if (consent == UpdateDataConsent.always) {
            await _settings.update(
              _settings.value.copyWith(mobileDataForUpdates: true),
            );
          }
        }
      }
      progress = 0;
      _set(UpdateStatus.downloading);
      final file = await _download(
        next,
        (value) {
          progress = value;
          notifyListeners();
        },
        mobileData: allowData,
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
