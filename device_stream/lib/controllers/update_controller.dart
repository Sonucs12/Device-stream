import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/update_errors.dart';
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
    Future<UpdateInfo?> Function()? updateLookup,
  })  : _updateLookup = updateLookup, _isMetered = isMetered ?? AndroidBridge.isUpdateNetworkMetered,
        _download = downloader ?? downloadUpdate,
        _cacheLookup = cacheLookup ?? cachedUpdate,
        _installApk = apkInstaller ?? AndroidBridge.installApk,
        _isAndroid = isAndroid ?? defaultTargetPlatform == TargetPlatform.android;

  final SettingsController _settings;
  final Future<UpdateInfo?> Function()? _updateLookup;
  static const _checkTimeout = Duration(minutes: 1);
  Future<({UpdateInfo? next, File? cached, bool velopackReady})>? _checkWork;
  ({UpdateInfo? next, File? cached, bool velopackReady})? _recent;
  DateTime? _recentAt;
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

  // Only lookup data here. A late result after a timeout cannot modify UI
  // state or discard a previously verified package.
  Future<({UpdateInfo? next, File? cached, bool velopackReady})> _lookupUpdate() async {
    if (_managedWindows && _updateLookup == null) {
      final next = await checkVelopackUpdate();
      return (
        next: next == null ? null : UpdateInfo(next.build,
          Uri.parse('https://github.com/Sonucs12/Device-stream/releases'),
          next.size, null, isVelopack: true),
        cached: null,
        velopackReady: next?.ready ?? false,
      );
    }
    final next = await (_updateLookup?.call() ?? findUpdate());
    final cached = next == null ? null : await _cacheLookup(next);
    return (next: next, cached: cached, velopackReady: false);
  }

  // A native Velopack check may still be running after the UI deadline.
  // Reuse it instead of starting a second concurrent native operation.
  Future<({UpdateInfo? next, File? cached, bool velopackReady})> _pendingCheck() {
    final recent = _recent;
    final at = _recentAt;
    // The check at start-up is reused for a few minutes, so tapping Check
    // right after opening the app answers at once.
    if (_updateLookup == null && recent != null && at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 5)) {
      return Future.value(recent);
    }
    return _checkWork ??= _lookupUpdate().then((result) {
      _recent = result;
      _recentAt = DateTime.now();
      return result;
    }).whenComplete(() { _checkWork = null; });
  }

  /// [quiet] is the check at startup, which shows nothing if it fails.
  Future<void> check({bool quiet = false}) async {
    if (busy || (appBuild == 0 && _updateLookup == null)) return;
    _set(UpdateStatus.checking);
    try {
      final seen = Future<void>.delayed(
        Duration(milliseconds: quiet ? 0 : 800),
      );
      final result = await _pendingCheck().timeout(_checkTimeout);
      await seen;
      final next = result.next;
      update = next;
      if (next?.isVelopack == true || (_managedWindows && _updateLookup == null)) {
        _velopackReady = result.velopackReady;
        progress = _velopackReady ? 1 : 0;
        _set(next == null ? UpdateStatus.current : _velopackReady
            ? UpdateStatus.readyToInstall : UpdateStatus.available);
        return;
      }
      _downloadedFile = result.cached;
      _downloadedUpdate = result.cached == null ? null : next;
      if (result.cached != null) {
        progress = 1;
        _set(UpdateStatus.readyToInstall);
        return;
      }
      _set(next == null ? UpdateStatus.current : UpdateStatus.available);
    } on TimeoutException {
      _set(quiet ? UpdateStatus.idle : UpdateStatus.failed,
          quiet ? null : 'Update check timed out. Check your connection and try again.');
    } catch (_) {
      _set(quiet ? UpdateStatus.idle : UpdateStatus.failed,
          quiet ? null : 'Could not check for updates. Check your internet connection and try again.');
    }
  }

  Future<void> install({
    required Future<UpdateDataConsent> Function(UpdateInfo) confirmMobileData,
  }) async {
    final next = update;
    if (next == null || busy) return;
    _recent = null; // What is on disk is about to change.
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
      debugPrint('Update failed: $e');
      _set(UpdateStatus.failed, updateErrorMessage(e,
        installing: status == UpdateStatus.installing, cached: hasDownloadedUpdate));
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
      debugPrint('Windows update failed: $e');
      _set(UpdateStatus.failed, updateErrorMessage(e,
        installing: _velopackReady, cached: _velopackReady));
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
