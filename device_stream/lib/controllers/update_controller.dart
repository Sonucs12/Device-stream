import 'dart:io';

import 'package:flutter/foundation.dart';

import '../services/android_bridge.dart';
import '../services/update_service.dart';
import 'settings_controller.dart';

enum UpdateStatus {
  idle, checking, current, available, preparing, downloading, installing,
  permissionRequired, readyToInstall, failed,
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
    Future<File?> Function(UpdateInfo)? cacheLookup,
    Future<bool> Function(String)? apkInstaller,
    bool? isAndroid,
  })  : _isMetered = isMetered ?? AndroidBridge.isUpdateNetworkMetered,
        _download = downloader ?? downloadUpdate,
        _cacheLookup = cacheLookup ?? cachedUpdate,
        _installApk = apkInstaller ?? AndroidBridge.installApk,
        _isAndroid = isAndroid ?? defaultTargetPlatform == TargetPlatform.android;

  final SettingsController _settings;
  final Future<bool> Function() _isMetered;
  final UpdateDownloader _download;
  final Future<File?> Function(UpdateInfo) _cacheLookup;
  final Future<bool> Function(String) _installApk;
  final bool _isAndroid;
  File? _downloadedFile;
  UpdateInfo? _downloadedUpdate;

  bool get hasDownloadedUpdate =>
      _downloadedFile != null && identical(_downloadedUpdate, update);
  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? update;
  double progress = 0;
  String? message;

  bool get busy =>
      status == UpdateStatus.checking ||
      status == UpdateStatus.preparing ||
      status == UpdateStatus.downloading ||
      status == UpdateStatus.installing;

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
      _downloadedFile = null;
      _downloadedUpdate = null;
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
      // An APK already downloaded in this session must not require new data
      // consent or a fake second download. When GitHub provides a checksum,
      // reverify it; otherwise only reuse this session's completed file.
      File? file;
      if (hasDownloadedUpdate && next.digest == null) {
        final saved = _downloadedFile!;
        if (await saved.exists() &&
            (next.size <= 0 || await saved.length() == next.size)) {
          file = saved;
        }
      }
      file ??= await _cacheLookup(next);
      if (file == null) {
        _downloadedFile = null;
        _downloadedUpdate = null;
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
        file = await _download(
          next,
          (value) {
            progress = value;
            notifyListeners();
          },
          mobileData: allowData,
        );
      }
      _downloadedFile = file;
      _downloadedUpdate = next;
      progress = 1;
      _set(UpdateStatus.installing);
      if (_isAndroid) {
        final started = await _installApk(file.path);
        _set(
          started ? UpdateStatus.readyToInstall : UpdateStatus.permissionRequired,
          started
              ? 'Confirm the installation on screen.'
              : 'Enable Allow from this source, return here, then tap Install update.',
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
