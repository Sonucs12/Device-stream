import 'dart:io';

import 'package:flutter/foundation.dart';

import '../services/android_bridge.dart';
import '../services/update_service.dart';
import '../services/windows_update.dart';
import '../services/velopack_update.dart';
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
  int _installerEventVersion = 0;
  File? _downloadedFile;
  UpdateInfo? _downloadedUpdate;

  bool _velopackReady = false;
  bool get _managedWindows => !_isAndroid && isVelopackInstallation;
  bool get hasDownloadedUpdate =>
      update?.isVelopack == true ? _velopackReady :
      _downloadedFile != null && identical(_downloadedUpdate, update);
  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? update;
  double progress = 0;
  UpdateDownloadBytes? windowsDownloadBytes;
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
      if (_managedWindows) {
        final next = await checkVelopackUpdate();
        _velopackReady = next?.ready ?? false;
        update = next == null ? null : UpdateInfo(next.build,
          Uri.parse('https://github.com/Sonucs12/Device-stream/releases'),
          next.size, null, isVelopack: true);
        progress = _velopackReady ? 1 : 0;
        await seen;
        _set(next == null ? UpdateStatus.current : _velopackReady
            ? UpdateStatus.readyToInstall : UpdateStatus.available);
        return;
      }
      update = await findUpdate();
      _downloadedFile = null;
      _downloadedUpdate = null;
      final next = update;
      if (next != null) {
        final cached = await _cacheLookup(next);
        if (cached != null) {
          _downloadedFile = cached;
          _downloadedUpdate = next;
          progress = 1;
          await seen;
          _set(UpdateStatus.readyToInstall);
          return;
        }
      }
      await seen;
      _set(next == null ? UpdateStatus.current : UpdateStatus.available);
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
    if (_managedWindows) {
      await _installVelopack(next);
      return;
    }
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
        final eventVersion = _installerEventVersion;
        final started = await _installApk(file.path);
        if (eventVersion != _installerEventVersion) return;
        _set(
          started ? UpdateStatus.readyToInstall : UpdateStatus.permissionRequired,
          started
              ? 'Follow Android’s installation prompts. Play Protect may scan the app first.'
              : 'Enable Allow from this source and return. Installation will continue if Android allows it.',
        );
      } else {
        await installOnWindows(file, next);
      }
    } catch (e) {
      if (!_isAndroid && next.isWindowsPatch && e is WindowsPatchMismatch) {
        try {
          final full = await findUpdate(allowWindowsPatch: false);
          if (full != null) {
            update = full;
            _downloadedFile = null;
            _downloadedUpdate = null;
            progress = 0;
            _set(UpdateStatus.available, 'The small update could not be applied. Use the full update instead.');
            return;
          }
        } catch (_) {
          // Keep the original error if the release lookup is unavailable.
        }
      }
      _set(UpdateStatus.failed, !_isAndroid && hasDownloadedUpdate
          ? 'Installation failed: $e\nThe downloaded update is kept. Tap Install update to retry.'
          : 'Update failed: $e');
    }
  }

  Future<void> _installVelopack(UpdateInfo next) async {
    try {
      if (!next.isVelopack) throw StateError('Check for updates again.');
      if (!_velopackReady) {
        windowsDownloadBytes = null;
        progress = 0;
        _set(UpdateStatus.downloading);
        await downloadVelopackUpdate(next.build, (value) {
          progress = value;
          notifyListeners();
        }, onBytes: (value) {
          windowsDownloadBytes = value;
          notifyListeners();
        });
        _velopackReady = true;
      }
      progress = 1;
      _set(UpdateStatus.installing);
      await applyVelopackUpdate(next.build);
      exit(0);
    } catch (e) {
      _set(UpdateStatus.failed, _velopackReady
        ? 'Installation failed: $e. The cached update can be retried.'
        : 'Update failed: $e. Check for updates and try again.');
    }
  }

  /// Handles the native permission handoff and any reported installer status.
  void onInstallerStatus(String event) {
    if (!_isAndroid || !hasDownloadedUpdate ||
        (status != UpdateStatus.installing &&
         status != UpdateStatus.readyToInstall &&
         status != UpdateStatus.permissionRequired)) return;
    switch (event) {
      case 'pending':
        _installerEventVersion++;
        _set(UpdateStatus.readyToInstall,
            'Follow Android’s installation prompts. Play Protect may scan the app first.');
      case 'permissionDenied':
        _installerEventVersion++;
        _set(UpdateStatus.permissionRequired,
            'Installation permission is required. Tap Install update to try again.');
      case 'cancelled':
        _installerEventVersion++;
        _set(UpdateStatus.readyToInstall,
            'Installation cancelled. Tap Install update to try again.');
      case 'blocked':
        _installerEventVersion++;
        _set(UpdateStatus.readyToInstall,
            'Android blocked the installation. Review the security message before proceeding.');
      case 'failed':
        _installerEventVersion++;
        _set(UpdateStatus.readyToInstall,
            'Android could not install this update. Review the error and try again.');
      case 'success':
        _installerEventVersion++;
        _set(UpdateStatus.current, 'Update installed.');
        update = null;
        _downloadedFile = null;
        _downloadedUpdate = null;
        notifyListeners();
    }
  }

  void _set(UpdateStatus next, [String? text]) {
    status = next;
    message = text;
    notifyListeners();
  }
}
