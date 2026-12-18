import '../core/random_token.dart';
import '../core/transfer_speed.dart';
import 'path_guard.dart';
import '../models/shared_item.dart';
import '../models/app_settings.dart';

/// Bytes supplied by the host for one actual file transfer, not media preview.
class OutgoingTransfer {
  OutgoingTransfer({required this.name, required this.total, required this.sent, this.id, this.sourceKey, this.acceptedPath});

  final String? id;
  final String? sourceKey;
  final String? acceptedPath;
  /// Immutable origin: explicit Send files offer or normal shared-file download.
  bool get directTransfer => sourceKey?.startsWith('offer|') ?? false;
  bool paused = false;
  bool streaming = false;
  bool ready = false;
  bool awaitingReceipt = false;
  int generation = 0;

  String get state => cancelled ? 'cancelled' : finished ? 'sent' : paused ? 'paused' : streaming ? 'sending' : ready ? 'ready' : awaitingReceipt ? 'awaiting' : 'interrupted';

  final String name;
  final int total;
  int sent;
  final speed = TransferSpeed();
  bool cancelled = false;
  bool finished = false;
  bool sentFully = false;
  double get progress => total == 0 ? 1.0 : (sent / total).clamp(0.0, 1.0).toDouble();
}

/// A consumed offer grants only selected files, to the same authenticated
/// session. Bind each accepted file to its first download ID for resume.
class AcceptedSendFile {
  AcceptedSendFile(this.guard, this.revision, {this.batch, this.localPath});
  final AcceptedSendBatch? batch;
  final String? localPath;
  final PathGuard guard;
  final String revision;
  String? transferId;
}

/// Only receiver-confirmed saves enter this receipt; no progress or history
/// scan is needed to decide when an accepted batch is finished.
class SendReceipt {
  SendReceipt(Iterable<String> paths, {required this.allOffered})
      : paths = Set.unmodifiable(paths);
  final Set<String> paths;
  final bool allOffered;
  int get count => paths.length;
  String get message => count == 1
      ? '1 file sent successfully.'
      : '${allOffered ? 'All ' : ''}$count files sent successfully.';
}

class AcceptedSendBatch {
  AcceptedSendBatch(this.remaining, this.offeredCount);
  int remaining;
  final int offeredCount;
  final sent = <String>{};
}

/// One device that was given access.
class ClientSession {
  ClientSession._(this.name, this.address, this.deviceId)
      : token = randomToken();

  String name;
  String address;

  /// Sent by newer viewers; it stays the same when they are renamed.
  final String? deviceId;
  final String token;
  DateTime lastSeen = DateTime.now();
  // Invalidate responses that began before this transport was disconnected.
  int linkGeneration = 0;
  bool get disconnected => lastSeen.millisecondsSinceEpoch == 0;
  int streams = 0;
  int previews = 0;
  final outgoing = <OutgoingTransfer>[];
  final recentOutgoing = <OutgoingTransfer>[];
  bool revoked = false;
  bool _allowDownloads = true;
  bool get allowDownloads => _allowDownloads;
  PathGuard? shareGuard;
  String? shareLabel;
  List<String>? sharedItems;
  List<SharedItem>? shareDisplayItems;
  String shareRevision = '';
  // File sharing consent is independent of the trusted pairing token.
  bool shareReviewInitialized = false;
  bool shareAccepted = true;
  String shareRequest = '';

  // A targeted send is separate from the device's browsable share.
  PathGuard? transferGuard;
  String transferRevision = '';
  String? transferLabel;
  List<String> transferItems = const [];
  String? lastPublicRevision;
  final acceptedSends = <String, AcceptedSendFile>{};

  void clearPendingOffer() {
    transferGuard = null;
    transferRevision = '';
    transferLabel = null;
    transferItems = const [];
  }

  /// A live authenticated request renews the lease. Local socket writes
  /// alone do not prove the receiving device is still reachable.
  /// 16 seconds also accommodates older clients that ping every 10 seconds.
  bool get isActive => !revoked && !disconnected &&
      DateTime.now().difference(lastSeen) < const Duration(seconds: 16);
}

/// The devices allowed to read the current share.
class SessionRegistry {
  SessionRegistry(this.onChanged, {int Function()? limit, this.onSendReceipt})
      : _limit = limit ?? (() => AppSettings.maxLimit);

  /// Devices that disconnected are remembered up to this many.
  static const _remembered = 40;

  final void Function() onChanged;
  final void Function(SendReceipt)? onSendReceipt;

  /// How many devices may be connected at once. Read on every use, so a new
  /// setting applies without restarting.
  final int Function() _limit;
  final _sessions = <ClientSession>[];
  bool _allowDownloads = true;
  bool get allowDownloads => _allowDownloads;

  bool canDownload(ClientSession session) =>
      !session.revoked && _allowDownloads && session.allowDownloads;

  void setAllowDownloads(bool allowed) {
    if (_allowDownloads == allowed) return;
    _allowDownloads = allowed;
    onChanged();
  }

  void setDeviceDownloads(ClientSession session, bool allowed) {
    if (!_sessions.contains(session) || session.revoked || session._allowDownloads == allowed) return;
    session._allowDownloads = allowed;
    onChanged();
  }

  /// Shown in the QR code and link. Replaced whenever a device is removed,
  /// so the removed device cannot use it again.
  String inviteCode = randomToken();

  List<ClientSession> get sessions => List.unmodifiable(_sessions);

  int get activeCount => _sessions.where((s) => s.isActive).length;

  /// A running listener alone does not mean anyone is using the share.
  bool get hasLiveViewers => _sessions.any((s) => s.isActive);

  /// Whether [session] may use the share now. A connected device always may;
  /// a new or returning one needs a free place.
  bool admits(ClientSession? session) =>
      (session?.isActive ?? false) || activeCount < _limit().clamp(1, AppSettings.maxLimit);

  /// The same check before a device has a token.
  bool hasRoom(String name, String address, [String? deviceId]) =>
      admits(_known(name, address, deviceId));

  /// A known device keeps its session, and with it any restrictions. Older
  /// viewers send no id and are matched by name and address.
  ClientSession? _known(String name, String address, String? deviceId) {
    for (final session in _sessions) {
      final same = deviceId != null
          ? session.deviceId == deviceId
          : session.deviceId == null &&
              session.name == name &&
              session.address == address;
      if (same) return session;
    }
    return null;
  }

  /// Returns null when the connection limit is reached.
  ClientSession? add(String name, String address, [String? deviceId]) {
    final known = _known(name, address, deviceId);
    if (!admits(known)) return null;
    if (known != null) {
      known
        ..name = name
        ..address = address
        ..lastSeen = DateTime.now();
      onChanged();
      return known;
    }
    if (_sessions.length >= _remembered) {
      final idle = _sessions.indexWhere((s) => !s.isActive);
      if (idle < 0) return null;
      _sessions.removeAt(idle);
    }
    final session = ClientSession._(name, address, deviceId);
    _sessions.add(session);
    onChanged();
    return session;
  }

  ClientSession? find(String token) {
    for (final session in _sessions) {
      if (_sameText(session.token, token)) return session;
    }
    return null;
  }

  bool isInvite(String code) => _sameText(inviteCode, code);

  /// Release active transport state without discarding permission or partial
  /// file data. A later authenticated request may establish a fresh link.
  void leave(ClientSession session) {
    if (!_sessions.contains(session) || session.disconnected) return;
    _disconnect(session);
    onChanged();
  }

  void _disconnect(ClientSession session) {
    session.lastSeen = DateTime.fromMillisecondsSinceEpoch(0);
    session.linkGeneration++;
    session.streams = 0;
    session.previews = 0;
    for (final transfer in session.outgoing.toList()) {
      if (transfer.id == null) {
        finishOutgoing(session, transfer, sentFully: false);
      } else {
        transfer.generation++;
        transfer.streaming = false;
        transfer.ready = false;
        transfer.awaitingReceipt = false;
      }
    }
  }

  void markNetworkLost() {
    var changed = false;
    for (final session in _sessions.toList()) {
      if (session.disconnected) continue;
      _disconnect(session);
      changed = true;
    }
    if (changed) onChanged();
  }

  void expireInactive() {
    var changed = false;
    for (final session in _sessions.toList()) {
      if (session.disconnected || session.isActive) continue;
      _disconnect(session);
      changed = true;
    }
    if (changed) onChanged();
  }

  void revoke(ClientSession session) {
    session.revoked = true;
    session.clearPendingOffer();
    discardAcceptedSends(session);
    _sessions.remove(session);
    inviteCode = randomToken();
    onChanged();
  }

  OutgoingTransfer? findOutgoing(ClientSession session, String id) =>
      [...session.outgoing, ...session.recentOutgoing].where((t) => t.id == id).firstOrNull;

  void pauseOutgoing(ClientSession session, OutgoingTransfer transfer) {
    if (!session.outgoing.contains(transfer) || transfer.cancelled || transfer.finished) return;
    transfer.paused = true;
    transfer.ready = false;
    transfer.awaitingReceipt = false;
    transfer.generation++;
    transfer.streaming = false;
    onChanged();
  }

  void resumeOutgoing(ClientSession session, OutgoingTransfer transfer) {
    if (!session.outgoing.contains(transfer) || transfer.cancelled || transfer.finished || transfer.streaming) return;
    transfer.paused = false;
    transfer.ready = true;
    transfer.awaitingReceipt = false;
    onChanged();
  }

  /// Keep a bounded record of sent, cancelled and interrupted responses.
  /// "Sent" means the host finished supplying bytes, not a remote disk receipt.
  void finishOutgoing(ClientSession session, OutgoingTransfer transfer, {required bool sentFully}) {
    if (!session.outgoing.remove(transfer)) return;
    transfer.finished = true;
    transfer.streaming = false;
    transfer.paused = false;
    transfer.ready = false;
    transfer.sentFully = sentFully && !transfer.cancelled;
    final path = transfer.acceptedPath;
    if (path != null && session.acceptedSends[path]?.transferId == transfer.id) {
      _finishAccepted(session, path, sent: transfer.sentFully);
    }
    if (!session.revoked && _sessions.contains(session)) {
      session.recentOutgoing.insert(0, transfer);
      if (session.recentOutgoing.length > 20) session.recentOutgoing.removeLast();
    }
    onChanged();
  }

  void _finishAccepted(ClientSession session, String path, {required bool sent}) {
    final grant = session.acceptedSends.remove(path);
    final batch = grant?.batch;
    if (batch == null) return;
    final local = grant?.localPath;
    if (sent && local != null) batch.sent.add(local);
    batch.remaining--;
    if (batch.remaining == 0 && batch.sent.isNotEmpty) {
      onSendReceipt?.call(SendReceipt(batch.sent, allOffered: batch.sent.length == batch.offeredCount));
    }
  }

  void discardAcceptedSends(ClientSession session) {
    for (final path in session.acceptedSends.keys.toList()) {
      _finishAccepted(session, path, sent: false);
    }
  }

  /// Cancel just one active response, without revoking the device or its share.
  void cancelOutgoing(ClientSession session, OutgoingTransfer transfer) {
    if (!_sessions.contains(session) || !session.outgoing.contains(transfer) || transfer.cancelled) return;
    transfer.cancelled = true;
    if (transfer.id != null) {
      transfer.generation++;
      finishOutgoing(session, transfer, sentFully: false);
    } else {
      onChanged();
    }
  }

  /// Takes the same time wherever the first difference is.
  static bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
