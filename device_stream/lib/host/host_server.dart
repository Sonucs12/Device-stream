import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;


import '../core/media_types.dart';
import '../core/random_token.dart';
import '../core/download_permission.dart';
import '../core/network_rules.dart';
import '../core/pairing_cancellation.dart';
import '../core/tls_identity.dart';
import '../models/remote_entry.dart';
import '../models/device_kind.dart';
import '../models/shared_item.dart';
import '../services/network_service.dart';
import 'byte_range.dart';
import 'failure_limiter.dart';
import 'path_guard.dart';
import 'session_registry.dart';

typedef Approve = Future<bool> Function(String name, String address);

/// Read-only HTTP server for one shared folder. It has no operation that
/// creates, changes or deletes files.
///
/// Only local (and optionally VPN) addresses are answered, and every device
/// has its own token that can be removed. All traffic is encrypted.
class HostServer {
  HostServer._(
    this._server,
    this._guard,
    this.registry,
    this._approve,
    this._allowVpn,
    this._rejectSelfConnections,
    this._cancelApproval,
    this._publicOffer,
    this._publicItems,
    this._requireAcceptance,
    this._onDeclined,
  ) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final PathGuard _guard;
  List<SharedItem> get shareDisplayItems => _guard.displayItems;
  PathGuard? _publicOffer;
  List<String> _publicItems;
  final _publicRevision = randomToken();
  final SessionRegistry registry;
  final Approve? _approve;
  final bool _allowVpn;
  final bool _rejectSelfConnections;
  final bool _requireAcceptance;
  final void Function(ClientSession, bool sharing)? _onDeclined;
  bool get hasPublicOffer => _publicOffer != null;
  final _limiter = FailureLimiter();
  bool _asking = false;
  final void Function()? _cancelApproval;
  String? _requestId;
  String? _requestAddress;
  bool _pairCancelled = false;

  int get port => _server.port;

  static Future<HostServer> start(
    String folder, {
    required TlsIdentity identity,
    Approve? approve,
    void Function()? cancelApproval,
    void Function()? onDevicesChanged,
    void Function(SendReceipt)? onSendReceipt,
    int port = 0,
    bool allowVpn = false,
    int Function()? maxDevices,
    List<String> files = const [],
    bool rejectSelfConnections = false,
    bool forTransfer = false,
    bool requireAcceptance = false,
    void Function(ClientSession, bool sharing)? onDeclined,
  }) async {
    // Chosen files replace the folder.
    final guard = files.isEmpty
        ? await PathGuard.folder(folder)
        : await PathGuard.files(files);
    final server = await HttpServer.bindSecure(
      InternetAddress.anyIPv4,
      port,
      identity.serverContext,
    );
    server.idleTimeout = const Duration(seconds: 30);
    return HostServer._(
      server,
      forTransfer ? await PathGuard.files(const []) : guard,
      SessionRegistry(onDevicesChanged ?? () {}, limit: maxDevices, onSendReceipt: onSendReceipt),
      approve,
      allowVpn,
      rejectSelfConnections,
      cancelApproval,
      forTransfer ? guard : null,
      forTransfer ? List.unmodifiable(files.map(p.basename)) : const [],
      requireAcceptance,
      onDeclined,
    );
  }

  Future<void> stop() => _server.close(force: true);

  /// Replace just this device's allowed paths, preserving its session/token.
  Future<void> replaceDeviceShare(ClientSession session, {required String folder, required List<String> files, required String label}) async {
    final guard = files.isEmpty ? await PathGuard.folder(folder) : await PathGuard.files(files);
    if (session.revoked || !registry.sessions.contains(session)) throw StateError('Device removed');
    session.shareGuard = guard;
    session.shareLabel = label;
    session.sharedItems = List.unmodifiable(files.isEmpty ? [folder] : files.map(p.basename));
    session.shareDisplayItems = guard.displayItems;
    session.shareRevision = randomToken().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    if (_requireAcceptance) _stageShare(session);
    registry.onChanged();
  }

  void _stageShare(ClientSession session) {
    session.shareAccepted = false;
    session.shareRequest = randomToken();
  }

  /// Explicit resend of the same share, with a fresh decision revision.
  bool requestShare(ClientSession session) {
    if (!registry.sessions.contains(session) || session.revoked ||
        (session.shareGuard ?? _guard).displayItems.isEmpty) return false;
    _stageShare(session);
    registry.onChanged();
    return true;
  }

  /// Offer files only to this already authenticated receiver. Its existing
  /// share and media URLs remain valid.
  Future<void> offerFiles(ClientSession session, List<String> files, String label) async {
    final guard = await PathGuard.files(files);
    if (!registry.sessions.contains(session) || !registry.canDownload(session)) {
      throw StateError('Receiver is no longer allowed to download.');
    }
    session.transferGuard = guard;
    session.transferRevision = randomToken().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    session.transferLabel = label;
    session.transferItems = List.unmodifiable(files.map(p.basename));
    registry.onChanged();
  }

  void clearOffers({bool cancelAccepted = true}) {
    if (_publicOffer != null) {
      _publicOffer = null;
      _publicItems = const [];
      // Invalidate QR invitations without revoking existing device tokens.
      registry.inviteCode = randomToken();
      if (_asking) {
        _pairCancelled = true;
        _cancelApproval?.call();
      }
    }
    for (final session in registry.sessions) {
      for (final transfer in List<OutgoingTransfer>.of(session.outgoing)) {
        if (transfer.directTransfer && (cancelAccepted || transfer.acceptedPath == null)) {
          registry.cancelOutgoing(session, transfer);
        }
      }
      session.clearPendingOffer();
      if (cancelAccepted) registry.discardAcceptedSends(session);
    }
    registry.onChanged();
  }

  String _prefix(ClientSession session) => session.shareRevision.isEmpty ? '' : '@share-${session.shareRevision}/';

  String? _relative(ClientSession session, String path) {
    final prefix = _prefix(session);
    if (prefix.isEmpty || path.isEmpty) return path;
    return path.startsWith(prefix) ? path.substring(prefix.length) : null;
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      await _route(request);
      await response.close();
    } catch (_) {
      // The viewer closed the connection (normal when seeking), was removed,
      // or a file became unreadable. Drop this response and keep serving.
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<void> _route(HttpRequest request) async {
    final response = request.response;
    final address = request.connectionInfo?.remoteAddress.address ?? '';
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');

    if (!isAllowedAddress(address, allowVpn: _allowVpn)) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    if (_limiter.isBlocked(address)) {
      response.statusCode = HttpStatus.tooManyRequests;
      return;
    }

    final path = request.uri.path;
    final auth = request.headers.value(HttpHeaders.authorizationHeader) ?? '';

    if (_rejectSelfConnections && request.method == 'POST' &&
        (path == '/join' || path == '/pair') &&
        await isOwnNetworkAddress(address)) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }

    if (request.method == 'POST' && path == '/join') {
      if (registry.isInvite(auth.replaceFirst('Invite ', ''))) {
        _grant(request, address);
      } else {
        _limiter.fail(address);
        response.statusCode = HttpStatus.unauthorized;
      }
      return;
    }
    if (request.method == 'POST' && path == '/pair/cancel') {
      final id = request.uri.queryParameters['request'];
      if (_asking && validPairRequestId(id) && id == _requestId && address == _requestAddress) {
        _pairCancelled = true;
        _cancelApproval?.call();
      }
      response.statusCode = HttpStatus.noContent;
      return;
    }
    if (request.method == 'POST' && path == '/pair') {
      await _pair(request, address);
      return;
    }

    final session = registry.find(auth.replaceFirst('Bearer ', ''));
    if (session == null) {
      _limiter.fail(address);
      response.statusCode = HttpStatus.unauthorized;
      return;
    }
    if (request.method == 'POST' && path == '/leave') {
      registry.leave(session);
      return;
    }
    if (!registry.admits(session)) {
      response.statusCode = HttpStatus.serviceUnavailable;
      return;
    }
    if (path == '/share-decision' && request.method == 'POST') {
      session.lastSeen = DateTime.now();
      final revision = request.uri.queryParameters['revision'];
      final action = request.uri.queryParameters['action'];
      if (revision == null || revision.isEmpty || revision != session.shareRequest ||
          (action != 'accept' && action != 'decline')) {
        response.statusCode = HttpStatus.conflict;
      } else {
        session.shareAccepted = action == 'accept';
        session.shareRequest = '';
        registry.onChanged();
        if (action == 'decline') _onDeclined?.call(session, true);
        response.write('ok');
      }
      _permissionHeader(response, session);
      return;
    }
    if (path == '/transfer-decision' && request.method == 'POST') {
      session.lastSeen = DateTime.now();
      await _decideOffer(request, session);
      _permissionHeader(response, session);
      return;
    }
    if (path == '/transfer-control' && (request.method == 'GET' || request.method == 'POST')) {
      session.lastSeen = DateTime.now();
      final id = request.uri.queryParameters['id'];
      final transfer = id == null ? null : registry.findOutgoing(session, id);
      if (transfer == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      if (request.method == 'POST') {
        switch (request.uri.queryParameters['action']) {
          case 'pause': registry.pauseOutgoing(session, transfer);
          case 'resume': registry.resumeOutgoing(session, transfer);
          case 'cancel': registry.cancelOutgoing(session, transfer);
          case 'complete':
            if (!transfer.cancelled && transfer.sent >= transfer.total) {
              registry.finishOutgoing(session, transfer, sentFully: true);
            }
          default: response.statusCode = HttpStatus.badRequest; return;
        }
      }
      response.write(transfer.state);
      return;
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      response.statusCode = HttpStatus.methodNotAllowed;
      return;
    }
    session.lastSeen = DateTime.now();
    _permissionHeader(response, session);
    final target = request.uri.queryParameters['path'] ?? '';
    switch (path) {
      case '/ping':
        response.write('ok');
      case '/list':
        await _list(request, target, session);
      case '/file':
        await _file(request, target, session, download: false);
      case '/download':
        await _file(request, target, session, download: true);
      case '/transfer-list':
        await _listOffer(request, session);
      case '/transfer-download':
        await _file(request, target, session, download: true, offer: true);
      default:
        response.statusCode = HttpStatus.notFound;
    }
  }

  String _nameOf(HttpRequest request) {
    final name = request.uri.queryParameters['name'] ?? 'Unknown device';
    return name.length > 40 ? name.substring(0, 40) : name;
  }

  String? _idOf(HttpRequest request) {
    final id = request.uri.queryParameters['id'] ?? '';
    return id.isEmpty || id.length > 64 ? null : id;
  }

  void _grant(HttpRequest request, String address) {
    final session = registry.add(_nameOf(request), address, _idOf(request));
    if (session == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
    } else {
      if (_requireAcceptance && !session.shareReviewInitialized) {
        session.shareReviewInitialized = true;
        session.shareAccepted = false;
        if (_guard.displayItems.isNotEmpty) _stageShare(session);
        registry.onChanged();
      }
      // Send-file QR/nearby invitations create an explicit transfer offer,
      // not a permanent Watch share. Rejoining never restores a revoked offer.
      final public = _publicOffer;
      if (public != null && session.lastPublicRevision != _publicRevision) {
        // A repeat join must not recreate an accepted or declined invitation.
        session.lastPublicRevision = _publicRevision;
        if (session.transferGuard == null) {
          session.transferGuard = public;
          session.transferRevision = _publicRevision;
          session.transferItems = _publicItems;
          session.transferLabel = _publicItems.length == 1 ? _publicItems.single : '${_publicItems.length} selected files';
          registry.onChanged();
        }
      }
      _permissionHeader(request.response, session);
      request.response.write(session.token);
    }
  }

  Future<void> _pair(HttpRequest request, String address) async {
    final ask = _approve;
    // One question at a time, so nobody can flood the screen with dialogs.
    if (ask == null || _asking) {
      request.response.statusCode = HttpStatus.forbidden;
      return;
    }
    _asking = true;
    _requestId = request.uri.queryParameters['request'];
    _requestAddress = address;
    _pairCancelled = false;
    try {
      final name = _nameOf(request);
      // No point asking the user when there is no place left.
      if (!registry.hasRoom(name, address, _idOf(request))) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
      } else if (await ask(name, address) && !_pairCancelled) {
        _grant(request, address);
      } else {
        if (!_pairCancelled) _limiter.fail(address);
        request.response.statusCode = HttpStatus.forbidden;
      }
    } finally {
      _asking = false;
      _requestId = null;
      _requestAddress = null;
      _pairCancelled = false;
    }
  }

  Future<void> _list(HttpRequest request, String path, ClientSession session) async {
    // Pending shares expose only the root names for the review dialog.
    if (!session.shareAccepted && (session.shareRequest.isEmpty || path.isNotEmpty)) {
      request.response.statusCode = HttpStatus.forbidden;
      return;
    }
    final relative = _relative(session, path);
    if (relative == null) {
      request.response.statusCode = HttpStatus.notFound;
      return;
    }
    final guard = session.shareGuard ?? _guard;
    final prefix = _prefix(session);
    final revision = session.shareRevision;
    final entries = <RemoteEntry>[];
    try {
      final children = await guard.children(relative);
      if (children == null) {
        request.response.statusCode = HttpStatus.notFound;
        return;
      }
      for (final MapEntry(key: name, value: item) in children.entries) {
        final stat = await item.stat();
        entries.add(
          RemoteEntry(
            name: name,
            path: path.isEmpty ? '$prefix$name' : '$path/$name',
            isDirectory: item is Directory,
            size: item is Directory ? 0 : stat.size,
            modified: stat.modified.millisecondsSinceEpoch,
          ),
        );
      }
    } on FileSystemException {
      // Android protects some folders, such as Android/data.
      request.response.statusCode = HttpStatus.forbidden;
      return;
    }
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    if (session.revoked || session.shareRevision != revision) {
      request.response.statusCode = HttpStatus.conflict;
      return;
    }
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode([for (final e in entries) e.toJson()]));
  }

  /// Consume precisely the revision the receiver reviewed. Empty paths mean
  /// decline; nonempty paths become private grants, separate from invitations.
  Future<void> _decideOffer(HttpRequest request, ClientSession session) async {
    final response = request.response;
    final revision = request.uri.queryParameters['revision'];
    final guard = session.transferGuard;
    if (revision == null || revision.isEmpty || revision != session.transferRevision || guard == null) {
      response.statusCode = HttpStatus.conflict;
      return;
    }
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > 1024 * 1024) {
        response.statusCode = HttpStatus.requestEntityTooLarge;
        return;
      }
    }
    final List<String> selected;
    try {
      final raw = jsonDecode(utf8.decode(bytes));
      if (raw is! List || raw.any((value) => value is! String)) {
        throw const FormatException('Invalid selection');
      }
      selected = raw.cast<String>().toSet().toList();
    } catch (_) {
      response.statusCode = HttpStatus.badRequest;
      return;
    }
    if (selected.isNotEmpty) {
      if (!registry.canDownload(session)) {
        response.statusCode = HttpStatus.forbidden;
        return;
      }
      final children = await guard.children('');
      final prefix = '@transfer-$revision/';
      if (selected.any((path) => !path.startsWith(prefix) ||
          children?[path.substring(prefix.length)] is! File)) {
        response.statusCode = HttpStatus.badRequest;
        return;
      }
    }
    // Another sender action may have replaced the draft during validation.
    if (session.revoked || session.transferRevision != revision ||
        !identical(session.transferGuard, guard)) {
      response.statusCode = HttpStatus.conflict;
      return;
    }
    if (selected.isNotEmpty && !registry.canDownload(session)) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    final batch = AcceptedSendBatch(selected.length, guard.selectedPaths.length);
    final prefix = '@transfer-$revision/';
    for (final path in selected) {
      session.acceptedSends[path] = AcceptedSendFile(guard, revision,
        batch: batch, localPath: guard.selectedPaths[path.substring(prefix.length)]);
    }
    session.clearPendingOffer();
    // An answered public invitation is no longer a pending send. Existing
    // grants and other already-created targeted requests remain intact.
    if (revision == _publicRevision) {
      _publicOffer = null;
      _publicItems = const [];
    }
    registry.onChanged();
    if (selected.isEmpty) _onDeclined?.call(session, false);
    response.write('ok');
  }

  Future<void> _listOffer(HttpRequest request, ClientSession session) async {
    final response = request.response;
    if (!registry.canDownload(session)) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    final guard = session.transferGuard;
    final revision = session.transferRevision;
    final entries = <RemoteEntry>[];
    if (guard != null) {
      final children = await guard.children('');
      for (final item in (children ?? const <String, FileSystemEntity>{}).entries) {
        final stat = await item.value.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        entries.add(RemoteEntry(name: item.key, path: '@transfer-$revision/${item.key}',
          isDirectory: false, size: stat.size, modified: stat.modified.millisecondsSinceEpoch));
      }
    }
    if (!registry.canDownload(session) || session.transferRevision != revision) {
      response.statusCode = HttpStatus.conflict;
      return;
    }
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode([for (final entry in entries) entry.toJson()]));
  }

  void _permissionHeader(HttpResponse response, ClientSession session) {
    response.headers.set('x-devicestream-device-kind', DeviceKind.local.name);
    response.headers.set(downloadPermissionHeader, registry.canDownload(session) ? 'allowed' : 'blocked');
    response.headers.set('x-devicestream-share', session.shareRevision.isEmpty ? 'original' : session.shareRevision);
    response.headers.set('x-devicestream-share-request', session.shareRequest);
    response.headers.set('x-devicestream-share-access', session.shareAccepted ? 'accepted' : 'blocked');
    response.headers.set('x-devicestream-transfer', registry.canDownload(session) ? session.transferRevision : '');
  }

  Future<void> _file(
    HttpRequest request,
    String path,
    ClientSession session, {
    required bool download,
    bool offer = false,
  }) async {
    final response = request.response;
    final linkGeneration = session.linkGeneration;
    final preview = !download && request.headers.value(mediaPreviewHeader) == '1';
    if (!registry.canDownload(session) && !preview) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    final accepted = offer ? session.acceptedSends[path] : null;
    if ((!offer && !session.shareAccepted) ||
        (offer && _requireAcceptance && accepted == null && session.transferGuard != null)) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    final revision = offer ? accepted?.revision ?? session.transferRevision : session.shareRevision;
    final prefix = '@transfer-$revision/';
    final relative = offer
        ? (revision.isNotEmpty && path.startsWith(prefix) ? path.substring(prefix.length) : null)
        : _relative(session, path);
    final guard = offer ? accepted?.guard ?? session.transferGuard : session.shareGuard ?? _guard;
    final real = relative == null || guard == null ? null : await guard.resolve(relative);
    if (real == null || !await File(real).exists()) {
      response.statusCode = HttpStatus.notFound;
      return;
    }

    final file = File(real);
    final canPreview = preview &&
        (mediaKindFor(real) != MediaKind.other || isSubtitle(real));
    bool permitted() => !session.revoked && session.linkGeneration == linkGeneration &&
        (offer || session.shareAccepted) &&
        (accepted != null ? identical(session.acceptedSends[path], accepted)
            : (offer ? session.transferRevision : session.shareRevision) == revision) &&
        (registry.canDownload(session) || canPreview);
    if (!permitted()) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    final length = await file.length();
    if (!permitted()) {
      response.statusCode = HttpStatus.forbidden;
      return;
    }
    final range = ByteRange.parse(
      request.headers.value(HttpHeaders.rangeHeader),
      length,
    );
    final id = preview ? null : request.headers.value('x-devicestream-transfer-id');
    final tracked = id != null && id.length == 32 && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id);
    if (accepted != null && request.method == 'GET' &&
        (!tracked || (accepted.transferId != null && accepted.transferId != id))) {
      response.statusCode = HttpStatus.conflict;
      return;
    }
    final sourceKey = '${offer ? 'offer' : 'share'}|$revision|$path|$length';
    final existing = tracked && id != null ? registry.findOutgoing(session, id) : null;
    if (existing != null && (existing.sourceKey != sourceKey || existing.cancelled || existing.finished || existing.paused)) {
      response.statusCode = HttpStatus.conflict;
      response.headers.set('x-devicestream-transfer-state', existing.state);
      return;
    }
    if (tracked && existing == null && session.outgoing.length >= 100) {
      response.statusCode = HttpStatus.serviceUnavailable;
      return;
    }
    response.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentTypeHeader, mimeTypeFor(real));

    if (range != null && !range.isSatisfiable) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
      return;
    }
    if (range != null) {
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes ${range.start}-${range.end}/$length',
      );
    }
    response.contentLength = range?.length ?? length;

    if (request.method != 'GET' || (length == 0 && accepted == null)) return;
    if (accepted != null) accepted.transferId = id;
    // Keep media preview traffic and actual file transfers separate.
    final outgoing = preview ? null : existing ?? OutgoingTransfer(
      name: p.basename(real), total: length, sent: range?.start ?? 0,
      id: tracked ? id : null, sourceKey: sourceKey,
      acceptedPath: accepted == null ? null : path,
    );
    if (outgoing != null) {
      outgoing.sent = range?.start ?? 0;
      outgoing.streaming = true;
      outgoing.ready = false;
      outgoing.awaitingReceipt = false;
      outgoing.generation++;
    }
    final generation = outgoing?.generation;
    session.streams++;
    if (outgoing == null) {
      session.previews++;
    } else {
      if (!session.outgoing.contains(outgoing)) session.outgoing.add(outgoing);
      registry.onChanged();
    }
    var supplied = false;
    try {
      await response.addStream(
        file
            .openRead(
          range?.start ?? 0,
          range == null ? length : range.end + 1,
        )
            .map((chunk) {
          // Revoking access or saving permission stops further download chunks.
          if (outgoing != null && (outgoing.cancelled || outgoing.paused || outgoing.generation != generation)) {
            throw const HttpException('Transfer stopped');
          }
          if (!permitted()) throw const HttpException('Permission changed');
          if (outgoing != null) outgoing.sent += chunk.length;
          return chunk;
        }),
      );
      supplied = true;
    } finally {
      if (session.linkGeneration == linkGeneration) session.streams--;
      if (outgoing == null) {
        if (session.linkGeneration == linkGeneration) session.previews--;
      } else if (outgoing.generation == generation && session.linkGeneration == linkGeneration) {
        outgoing.streaming = false;
        if (outgoing.id == null) {
          registry.finishOutgoing(session, outgoing, sentFully: supplied && outgoing.sent >= outgoing.total);
        } else {
          outgoing.awaitingReceipt = supplied && outgoing.sent >= outgoing.total;
          registry.onChanged();
        }
      }
    }
  }
}
