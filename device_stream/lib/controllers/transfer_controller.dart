import 'package:flutter/foundation.dart';

import '../client/file_download.dart';
import '../client/remote_client.dart';
import '../models/remote_entry.dart';
import '../services/storage_service.dart';

enum TransferStatus { running, paused, done, failed }

/// State of one download. Each row listens to its own [Transfer], so progress
/// updates rebuild only that row.
class Transfer extends ChangeNotifier {
  Transfer(this._download);

  final FileDownload _download;
  final _sinceUpdate = Stopwatch()..start();

  TransferStatus status = TransferStatus.paused;
  int received = 0;
  String? message;

  RemoteEntry get entry => _download.entry;
  Uri get source => _download.uri;

  double get progress => entry.size == 0 ? 0 : received / entry.size;

  Future<void> start() async {
    if (status == TransferStatus.running || status == TransferStatus.done) {
      return;
    }
    status = TransferStatus.running;
    message = null;
    notifyListeners();
    try {
      message = await _download.run(_onProgress);
      status = TransferStatus.done;
    } on RemoteException catch (e) {
      status = e.message == 'Paused'
          ? TransferStatus.paused
          : TransferStatus.failed;
      message = e.message;
    } catch (_) {
      // Closing the connection on pause also ends up here.
      status = _pauseRequested ? TransferStatus.paused : TransferStatus.failed;
      message = _pauseRequested ? 'Paused' : 'Connection lost.';
    }
    _pauseRequested = false;
    notifyListeners();
  }

  bool _pauseRequested = false;

  void pause() {
    if (status != TransferStatus.running) return;
    _pauseRequested = true;
    _download.cancel();
  }

  void _onProgress(int bytes) {
    received = bytes;
    // At most ten repaints a second.
    if (_sinceUpdate.elapsedMilliseconds < 100) return;
    _sinceUpdate.reset();
    notifyListeners();
  }
}

/// The list of downloads. It notifies only when a transfer is added.
class TransferController extends ChangeNotifier {
  final List<Transfer> _items = [];

  List<Transfer> get items => List.unmodifiable(_items);

  Future<String> add(RemoteClient client, RemoteEntry entry) async {
    if (!await ensureStorageAccess()) return 'Storage permission is needed.';
    final directory = await downloadDirectory();
    final uri = client.secureFileUri(entry.path);

    final busy = _items.any(
      (t) => t.source == uri && t.status == TransferStatus.running,
    );
    if (busy) return 'Already downloading.';
    // A stopped attempt may hold an old token, so it is replaced. The new one
    // continues from the same partial file.
    _items.removeWhere(
      (t) => t.source == uri && t.status != TransferStatus.done,
    );

    final transfer = Transfer(
      FileDownload(
        uri: uri,
        headers: client.headers,
        entry: entry,
        directory: directory,
        newClient: client.newClient,
      ),
    );
    _items.insert(0, transfer);
    notifyListeners();
    transfer.start();
    return 'Download started.';
  }
}
