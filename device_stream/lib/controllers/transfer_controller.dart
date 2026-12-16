import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../client/file_download.dart';
import '../client/remote_client.dart';
import '../core/events.dart';
import '../core/media_types.dart';
import '../core/download_permission.dart';
import '../core/network_rules.dart';
import '../core/safe_name.dart';
import '../core/transfer_speed.dart';
import '../models/remote_entry.dart';
import '../services/android_bridge.dart';
import '../services/download_library.dart';
import '../services/storage_service.dart';
import 'settings_controller.dart';

enum TransferStatus { running, paused, done, failed }

/// State of one download. Each row listens to its own [Transfer], so progress
/// updates rebuild only that row.
class Transfer extends ChangeNotifier {
  Transfer(this._download, this._id, this._blocked);

  final FileDownload _download;
  final int _id;

  /// Returns why downloading is not allowed right now, or null.
  final Future<String?> Function() _blocked;

  /// Called with the saved path when the file is complete.
  void Function(String path)? onDone;
  VoidCallback? onFailed;
  Future<void> Function()? onRemoteCancel;
  Timer? _controlTimer;
  bool _checkingControl = false;
  Future<void>? _pauseSync;
  bool _started = false;

  void stopMonitoring() {
    _controlTimer?.cancel();
    _controlTimer = null;
  }

  void _monitor() {
    _controlTimer ??= Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_checkControl()));
  }

  Future<void> _checkControl() async {
    if (_checkingControl || cancelling || _pauseSync != null || status == TransferStatus.done) return;
    _checkingControl = true;
    try {
      final state = await _download.control();
      if (cancelling || _pauseSync != null || status == TransferStatus.done || _controlTimer == null) return;
      if (state == 'cancelled') {
        await onRemoteCancel?.call();
      } else if (state == 'paused') {
        if (status == TransferStatus.running) {
          _pauseRequested = true;
          _download.cancel();
        } else if (status == TransferStatus.failed) {
          status = TransferStatus.paused;
          message = 'Paused';
          notifyListeners();
        }
      } else if (state == 'ready' && _running == null && status != TransferStatus.running) {
        unawaited(start());
      }
    } catch (_) {
      // Losing the control connection is not itself a pause or cancellation.
    } finally {
      _checkingControl = false;
    }
  }

  final _sinceUpdate = Stopwatch()..start();
  final _sinceNotice = Stopwatch()..start();

  TransferStatus status = TransferStatus.paused;
  int received = 0;
  final speed = TransferSpeed();
  String? message;
  bool openWhenDone = false;

  /// Which remote file this is, to show progress on its button.
  String key = '';

  RemoteEntry get entry => _download.entry;
  bool get directTransfer => entry.transferOffer;
  Uri get source => _download.uri;

  double get progress => entry.size == 0 ? 0 : received / entry.size;

  bool cancelling = false;
  Future<void>? _running;

  Future<void> start() {
    if (_running != null || cancelling || status == TransferStatus.done) {
      return Future.value();
    }
    _monitor();
    final run = _start();
    _running = run;
    return run.whenComplete(() => _running = null);
  }

  Future<void> _start() async {
    if (status == TransferStatus.running || status == TransferStatus.done) {
      return;
    }
    status = TransferStatus.running;
    message = null;
    notifyListeners();

    String? saved;
    try {
      await _pauseSync;
      if (_started && !_pauseRequested && !cancelling) {
        final state = await _download.control('resume');
        if (state == 'cancelled') throw const RemoteException('Cancelled by sender');
      }
      _started = true;
      final reason = await _blocked();
      if (cancelling || _pauseRequested) throw const RemoteException('Paused');
      if (reason != null) throw RemoteException(reason);
      _notice();
      saved = await _download.run(_onProgress);
      status = TransferStatus.done;
      stopMonitoring();
      try { await _download.control('complete'); } catch (_) { /* The local file is already saved. */ }
      message = saved;
    } on RemoteException catch (e) {
      status = e.message == 'Paused'
          ? TransferStatus.paused
          : TransferStatus.failed;
      message = e.message;
    } catch (_) {
      // Closing the stream on either device can look like a network error.
      String? remoteState;
      if (!_pauseRequested && !cancelling) {
        try { remoteState = await _download.control(); } catch (_) {}
      }
      final paused = _pauseRequested || remoteState == 'paused';
      status = paused ? TransferStatus.paused : TransferStatus.failed;
      message = remoteState == 'cancelled' ? 'Cancelled by sender' : paused ? 'Paused' : 'Connection lost.';
    }
    _pauseRequested = false;
    await AndroidBridge.cancelNotification(_id);
    notifyListeners();
    if (message == 'Cancelled by sender' && !cancelling) {
      // Run after this attempt unwinds so discard can wait for its file handle.
      unawaited(Future<void>(() async { await onRemoteCancel?.call(); }));
    } else if (saved != null) {
      await AndroidBridge.notify(_id, 'Download complete', entry.name);
      onDone?.call(saved);
    } else if (status == TransferStatus.failed && !cancelling) {
      await AndroidBridge.notify(_id, 'Download failed', entry.name);
      onFailed?.call();
    }
  }

  /// Stop a queued, paused or running transfer and discard its incomplete data.
  /// A file already successfully renamed into the library is never deleted.
  Future<bool> discard() async {
    if (cancelling || status == TransferStatus.done) return false;
    cancelling = true;
    _download.cancel();
    notifyListeners();
    try {
      await _running;
      if (status == TransferStatus.done) return false;
      await _pauseSync;
      await _download.control('cancel');
      await _download.discardPartial();
      stopMonitoring();
      await AndroidBridge.cancelNotification(_id);
      return true;
    } catch (_) {
      message = 'Could not synchronize cancellation. Reconnect and try again.';
      return false;
    } finally {
      cancelling = false;
      notifyListeners();
    }
  }

  bool _pauseRequested = false;

  void pause() {
    if (status != TransferStatus.running || cancelling) return;
    _pauseRequested = true;
    _download.cancel();
    final sync = _syncPause();
    _pauseSync = sync;
    unawaited(sync.whenComplete(() => _pauseSync = null));
  }

  Future<void> _syncPause() async {
    try { await _download.control('pause'); } catch (_) { /* Keep the partial file for retry. */ }
  }

  void _onProgress(int bytes) {
    received = bytes;
    if (_sinceNotice.elapsedMilliseconds >= 1000) _notice();
    // At most four visual progress notifications per second. I/O and
    // transfer control continue independently at full speed.
    if (_sinceUpdate.elapsedMilliseconds < 250) return;
    _sinceUpdate.reset();
    notifyListeners();
  }

  void _notice() {
    _sinceNotice.reset();
    AndroidBridge.notify(
      _id,
      'Downloading',
      entry.name,
      progress: (progress * 100).floor(),
    );
  }
}

/// Downloads in progress, and the files already saved on this device. It
/// notifies when either list changes, not on progress.
class TransferController extends ChangeNotifier {
  TransferController(this._settings) {
    refresh();
  }

  final SettingsController _settings;
  final List<Transfer> _items = [];
  final _completed = <String, String>{};
  List<SavedFile> saved = const [];
  EventHandler? onEvent;
  int _nextId = 100;

  List<Transfer> get items => List.unmodifiable(_items);
  List<Transfer> itemsFor({required bool direct}) =>
      _items.where((transfer) => transfer.directTransfer == direct).toList(growable: false);

  // Stays true between the files of a batch.
  int _batches = 0;

  bool get downloading =>
      _batches > 0 || _items.any((t) => t.status == TransferStatus.running);

  static String _keyOf(RemoteClient client, String path) =>
      '${client.fingerprint}|$path';

  /// The unfinished download of a remote file, if any.
  Transfer? find(RemoteClient client, String path) {
    final key = _keyOf(client, path);
    return _items.where((t) => t.key == key).firstOrNull;
  }

  Future<void> cancel(Transfer transfer) async {
    if (!_items.contains(transfer) || transfer.cancelling) return;
    if (!await transfer.discard()) return;
    _items.remove(transfer);
    transfer.removeListener(_onStatus);
    notifyListeners();
    onEvent?.call('Cancelled ${transfer.entry.name}.');
  }

  /// Where a remote file was already downloaded to, if it was.
  String? savedPath(RemoteEntry entry) {
    final name = safeFileName(entry.name);
    return saved
        .where((f) => f.name == name && f.size == entry.size)
        .firstOrNull
        ?.file
        .path;
  }

  Future<void> refresh() async {
    saved = await listDownloads();
    notifyListeners();
  }

  Future<void> open(String path) => _report(openDownload(path));

  Future<void> share(String path) => _report(shareDownload(path));

  Future<void> showInFolder(String path) => _report(showDownloadInFolder(path));

  Future<void> _report(Future<String?> action) async {
    final problem = await action;
    if (problem != null) onEvent?.call(problem, error: true);
  }

  Future<void> delete(SavedFile file) async {
    try {
      await file.file.delete();
    } on FileSystemException {
      onEvent?.call('Could not delete ${file.name}.', error: true);
    }
    _completed.removeWhere((_, path) => path == file.file.path);
    await refresh();
  }

  static String _versionKey(String key, RemoteEntry entry) =>
      '$key|${entry.size}|${entry.modified}';

  /// Open only the correct remote file, via the permission-checked download
  /// pipeline. An unrelated local file with the same name is not equivalent.
  Future<String?> openRemote(RemoteClient client, RemoteEntry entry) async {
    if (entry.isDirectory || isRunnable(entry.name)) return 'This file cannot be opened from DeviceStream.';
    if (!client.downloadsAllowed.value) return downloadDeniedMessage;
    if (!await ensureStorageAccess()) return 'Storage permission is needed.';
    final path = _completed[_versionKey(_keyOf(client, entry.path), entry)];
    if (path != null && await File(path).exists() && await File(path).length() == entry.size) {
      return openDownload(path);
    }
    final existing = find(client, entry.path);
    if (existing != null && !existing.cancelling &&
        existing.entry.size == entry.size && existing.entry.modified == entry.modified &&
        existing.status != TransferStatus.done) {
      existing.openWhenDone = true;
      if (existing.status != TransferStatus.running) existing.start();
      return 'The file will open when the download finishes.';
    }
    return add(client, entry, open: true);
  }

  Future<String> add(
    RemoteClient client,
    RemoteEntry entry, {
    bool open = false,
  }) async {
    if (!client.downloadsAllowed.value) return downloadDeniedMessage;
    if (!await ensureStorageAccess()) return 'Storage permission is needed.';
    await AndroidBridge.requestNotifications();
    final directory = await downloadDirectory();
    final transfer = _queue(client, entry, directory, open: open);
    if (transfer == null) return 'Already downloading.';
    transfer.start();
    return 'Download started.';
  }

  /// Downloads several files one after another, skipping those already saved.
  Future<String> addAll(RemoteClient client, List<RemoteEntry> entries, {Future<void> Function(List<RemoteEntry>)? beforeQueue}) async {
    if (!client.downloadsAllowed.value) return downloadDeniedMessage;
    if (!await ensureStorageAccess()) return 'Storage permission is needed.';
    await AndroidBridge.requestNotifications();
    final directory = await downloadDirectory();
    final eligible = <RemoteEntry>[];
    for (final entry in entries) {
      final file = File(p.join(directory.path, safeFileName(entry.name)));
      if (entry.transferOffer) {
        final saved = _completed[_versionKey(_keyOf(client, entry.path), entry)];
        if (saved != null && await File(saved).exists() && await File(saved).length() == entry.size) continue;
      } else if (await file.exists() && await file.length() == entry.size) {
        continue;
      }
      eligible.add(entry);
    }
    await beforeQueue?.call(eligible);
    final queued = <Transfer>[];
    for (final entry in eligible) {
      final transfer = _queue(client, entry, directory);
      if (transfer != null) queued.add(transfer..message = 'Waiting');
    }
    if (queued.isEmpty) return 'Nothing new to download.';
    _run(queued);
    return 'Downloading ${queued.length} files.';
  }

  Future<void> _run(List<Transfer> queued) async {
    _batches++;
    notifyListeners();
    for (final transfer in queued) {
      // It may have been replaced by a new attempt meanwhile.
      if (_items.contains(transfer)) await transfer.start();
    }
    _batches--;
    notifyListeners();
  }

  /// Adds a download without starting it. Returns null if it is running.
  Transfer? _queue(
    RemoteClient client,
    RemoteEntry entry,
    Directory directory, {
    bool open = false,
  }) {
    final uri = client.secureDownloadUri(entry.path, offer: entry.transferOffer);

    final key = _keyOf(client, entry.path);
    final busy = _items.any(
      (t) => t.key == key && (t.status == TransferStatus.running || t.cancelling || t.status == TransferStatus.done),
    );
    if (busy) return null;
    // A stopped attempt may hold an old token, so it is replaced. The new one
    // continues from the same partial file.
    final previous = _items.where((t) => t.key == key).firstOrNull;
    if (previous != null) {
      previous.stopMonitoring();
      previous.removeListener(_onStatus);
      _items.remove(previous);
    }

    final transfer = Transfer(
      FileDownload(
        uri: uri,
        headers: client.headers,
        entry: entry,
        directory: directory,
        newClient: client.newClient,
        transferId: previous != null && previous.entry.size == entry.size && previous.entry.modified == entry.modified
            ? previous._download.transferId : null,
      ),
      _nextId++,
      () => _blocked(client),
    )
      ..openWhenDone = open
      ..key = _keyOf(client, entry.path);
    if (previous != null && previous.entry.size == entry.size && previous.entry.modified == entry.modified) {
      transfer.received = previous.received;
      transfer._started = true;
    }
    transfer.onRemoteCancel = () => cancel(transfer);
    transfer.addListener(_onStatus);
    transfer.onDone = (path) => _finished(transfer, path);
    transfer.onFailed = () => onEvent?.call(
          '${entry.name}: ${transfer.message}',
          error: true,
        );
    _items.insert(0, transfer);
    notifyListeners();
    return transfer;
  }

  /// Local networks never use mobile data. A VPN can.
  Future<String?> _blocked(RemoteClient client) async {
    if (!client.downloadsAllowed.value) return downloadDeniedMessage;
    if (_settings.value.mobileData || !isVpnAddress(client.host)) return null;
    return await AndroidBridge.onMobileData()
        ? 'Not downloading over mobile data. Change this in Settings.'
        : null;
  }

  bool _wasDownloading = false;

  // Tells listeners when downloading starts or stops, not on every step.
  void _onStatus() {
    if (downloading == _wasDownloading) return;
    _wasDownloading = downloading;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final transfer in _items) {
      transfer.stopMonitoring();
      transfer.removeListener(_onStatus);
    }
    super.dispose();
  }

  Future<void> _finished(Transfer transfer, String path) async {
    // Listed first, so its button never falls back to "Download".
    _completed[_versionKey(transfer.key, transfer.entry)] = path;
    saved = await listDownloads();
    _items.remove(transfer);
    notifyListeners();
    onEvent?.call('Downloaded ${transfer.entry.name}.');
    if (transfer.openWhenDone) await open(path);
  }
}
