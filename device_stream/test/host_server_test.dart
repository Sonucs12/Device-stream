import 'dart:convert';
import 'dart:io';

import 'package:device_stream/client/file_download.dart';
import 'package:device_stream/client/offer_sender.dart';
import 'package:device_stream/client/remote_client.dart';
import 'package:device_stream/controllers/connections_controller.dart';
import 'package:device_stream/core/media_types.dart';
import 'package:device_stream/core/network_rules.dart';
import 'package:device_stream/core/safe_name.dart';
import 'package:device_stream/core/tls_identity.dart';
import 'package:device_stream/host/byte_range.dart';
import 'package:device_stream/host/host_server.dart';
import 'package:device_stream/host/session_registry.dart';
import 'package:device_stream/host/offer_receiver.dart';
import 'package:device_stream/models/nearby_device.dart';
import 'package:device_stream/models/device_kind.dart';
import 'package:device_stream/models/pairing_info.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;
  late Directory shared;
  late HostServer server;
  late RemoteClient client;
  late TlsIdentity identity;
  final receipts = <SendReceipt>[];

  setUpAll(() => identity = TlsIdentity.generate());

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ds_test');
    shared = await Directory(p.join(temp.path, 'shared')).create();
    await File(p.join(shared.path, 'a.mp4')).writeAsString('0123456789');
    await File(p.join(temp.path, 'secret.txt')).writeAsString('private');
    receipts.clear();
    server = await HostServer.start(shared.path, identity: identity, onSendReceipt: receipts.add);
    client = await RemoteClient.join(
      PairingInfo(
        hosts: const ['127.0.0.1'],
        port: server.port,
        code: server.registry.inviteCode,
        name: 'test',
        fingerprint: identity.fingerprint,
      ),
      'viewer',
    );
  });

  tearDown(() async {
    client.close();
    await server.stop();
    await temp.delete(recursive: true);
  });

  Future<int> status(Uri uri, Map<String, String> headers) async {
    final http = newPinnedClient(identity.fingerprint);
    final request = await http.getUrl(uri);
    headers.forEach(request.headers.set);
    final response = await request.close();
    await response.drain<void>();
    http.close();
    return response.statusCode;
  }

  test('share review gates access and declining preserves pairing for a fresh request', () async {
    final outcomes = <bool>[];
    final guarded = await HostServer.start(shared.path, identity: identity, requireAcceptance: true,
        onAccepted: (_, sharing) => outcomes.add(sharing));
    addTearDown(guarded.stop);
    final invite = PairingInfo(hosts: const ['127.0.0.1'], port: guarded.port,
      code: guarded.registry.inviteCode, name: 'host', fingerprint: identity.fingerprint);
    final receiver = await RemoteClient.join(invite, 'phone', deviceId: 'review-phone');
    addTearDown(receiver.close);
    await receiver.ping();
    final session = guarded.registry.sessions.single;
    final token = session.token;
    final revision = receiver.shareRequest;
    expect(revision, isNotEmpty);
    expect(receiver.shareAccepted, isFalse);
    final file = (await receiver.list('')).single;
    expect(await status(receiver.secureDownloadUri(file.path), receiver.headers), 403);
    await receiver.decideShare(revision, accept: false);
    expect(session.shareRequest, isEmpty);
    expect(receiver.shareRequest, isEmpty);
    expect(receiver.shareAccepted, isFalse);
    await expectLater(receiver.list(''), throwsA(isA<RemoteException>()));
    expect(guarded.requestShare(session), isTrue);
    await receiver.ping();
    expect(receiver.shareRequest, isNot(revision));
    await receiver.decideShare(receiver.shareRequest, accept: true);
    expect(outcomes, [true]);
    expect(receiver.shareAccepted, isTrue);
    expect(receiver.shareRequest, isEmpty);
    expect(await status(receiver.secureDownloadUri(file.path), receiver.headers), 200);
    expect(session.token, token);
  });

  test('authenticated host reports its actual platform type', () async {
    expect(client.deviceKind, DeviceKind.local);
    await client.ping();
    expect(client.deviceKind, DeviceKind.local);
    expect(DeviceKind.parse('unrecognized'), DeviceKind.unknown);
  });

  test('re-sharing changes only the selected device and rejects old paths', () async {
    final second = await RemoteClient.join(
      PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
          code: server.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
      'second',
    );
    addTearDown(second.close);
    final chosen = await File(p.join(temp.path, 'new.pdf')).writeAsString('new');
    final session = server.registry.sessions.first;
    server.registry.setDeviceDownloads(session, false);
    await server.replaceDeviceShare(session, folder: '', files: [chosen.path], label: 'new.pdf');
    expect(session.sharedItems, ['new.pdf']);
    expect(server.registry.sessions.last.sharedItems, isNull);
    await client.ping();
    expect(client.shareRevision.value, isNot('original'));
    expect(client.downloadsAllowed.value, isFalse);
    final entries = await client.list('');
    expect(entries.single.name, 'new.pdf');
    expect(await status(client.secureFileUri('a.mp4'), client.previewHeaders), 404);
    expect((await second.list('')).single.name, 'a.mp4');
    server.registry.setDeviceDownloads(session, true);
    await client.ping();
    expect(await status(client.secureDownloadUri(entries.single.path), client.headers), 200);
  });

  test('renaming a viewer does not lift its restrictions', () async {
    Future<RemoteClient> join(String name) => RemoteClient.join(
          PairingInfo(
            hosts: const ['127.0.0.1'],
            port: server.port,
            code: server.registry.inviteCode,
            name: 'test',
            fingerprint: identity.fingerprint,
          ),
          name,
          deviceId: 'phone-1',
        );
    final first = await join('phone');
    addTearDown(first.close);
    final session = server.registry.sessions.last;
    server.registry.setDeviceDownloads(session, false);
    final again = await join('renamed phone');
    addTearDown(again.close);
    expect(server.registry.sessions.last, same(session));
    expect(session.name, 'renamed phone');
    expect(again.downloadsAllowed.value, isFalse);
  });

  test('production host rejects local join and pair before granting access', () async {
    var asked = false;
    final guarded = await HostServer.start(
      shared.path, identity: identity, rejectSelfConnections: true,
      approve: (_, _) async { asked = true; return true; },
    );
    addTearDown(guarded.stop);
    final invite = PairingInfo(hosts: const ['127.0.0.1'], port: guarded.port,
        code: guarded.registry.inviteCode, name: 'self', fingerprint: identity.fingerprint);
    await expectLater(RemoteClient.join(invite, 'self'), throwsA(isA<RemoteException>()));
    await expectLater(RemoteClient.request(NearbyDevice(address: '127.0.0.1',
        port: guarded.port, name: 'self', fingerprint: identity.fingerprint), 'self'),
        throwsA(isA<RemoteException>()));
    expect(guarded.registry.sessions, isEmpty);
    expect(asked, isFalse);
  });

  test('download activity is tracked separately from preview traffic', () async {
    final observed = <String>[];
    late HostServer activityHost;
    activityHost = await HostServer.start(shared.path, identity: identity,
      onDevicesChanged: () {
        for (final session in activityHost.registry.sessions) {
          for (final transfer in session.outgoing) {
            observed.add(transfer.name);
          }
        }
      },
    );
    addTearDown(activityHost.stop);
    final viewer = await RemoteClient.join(
      PairingInfo(hosts: const ['127.0.0.1'], port: activityHost.port,
          code: activityHost.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
      'viewer',
    );
    addTearDown(viewer.close);
    expect(await status(viewer.secureFileUri('a.mp4'), viewer.previewHeaders), 200);
    expect(observed, isEmpty);
    expect(await status(viewer.secureDownloadUri('a.mp4'), viewer.headers), 200);
    expect(observed, ['a.mp4']);
    final session = activityHost.registry.sessions.single;
    expect(session.outgoing, isEmpty);
    expect(session.recentOutgoing, hasLength(1));
    expect(session.recentOutgoing.single.name, 'a.mp4');
    expect(session.recentOutgoing.single.sent, 10);
    expect(session.recentOutgoing.single.finished, isTrue);
    expect(session.recentOutgoing.single.sentFully, isTrue);
  });

  test('idle server and disconnected viewers do not require replacement confirmation', () {
    final registry = server.registry;
    final session = registry.sessions.single;
    expect(registry.hasLiveViewers, isTrue);
    registry.leave(session);
    expect(registry.hasLiveViewers, isFalse);
    session.streams = 1; // A stale socket is not evidence of a live peer.
    expect(registry.hasLiveViewers, isFalse);
    session.streams = 0;
    expect(registry.hasLiveViewers, isFalse);
  });

  test('nearby offers require explicit receiver approval', () async {
    final receiverIdentity = TlsIdentity.generate();
    var approved = false;
    var attempts = 0;
    final receiver = await OfferReceiver.start(receiverIdentity, approveNearby: (_) async {
      attempts++;
      return approved;
    });
    addTearDown(receiver.stop);
    final share = PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
      code: server.registry.inviteCode, name: 'sender', fingerprint: identity.fingerprint);
    final target = receiver.info(const ['127.0.0.1']);
    await expectLater(sendOffer(target, share, nearby: true), throwsA(isA<RemoteException>()));
    expect(attempts, 1);
    approved = true;
    await sendOffer(target, share, nearby: true);
    expect((await receiver.offer).fingerprint, identity.fingerprint);
    expect(attempts, 2);
  });

  test('sending to the same certificate is rejected before networking', () async {
    final receiver = await OfferReceiver.start(identity);
    addTearDown(receiver.stop);
    final share = PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
        code: server.registry.inviteCode, name: 'self', fingerprint: identity.fingerprint);
    await expectLater(sendOffer(receiver.info(const ['127.0.0.1']), share),
        throwsA(isA<RemoteException>()));
  });

  test('discarding an incomplete download never removes a completed file', () async {
    final entry = (await client.list('')).single;
    final directory = await Directory(p.join(temp.path, 'downloads')).create();
    final completed = await File(p.join(directory.path, entry.name)).writeAsString('keep');
    final download = FileDownload(
      uri: client.secureDownloadUri(entry.path), headers: client.headers,
      entry: entry, directory: directory, newClient: client.newClient,
    );
    await download.partialFile.writeAsString('012');
    await download.discardPartial();
    expect(await download.partialFile.exists(), isFalse);
    expect(await completed.readAsString(), 'keep');
    await download.discardPartial();
  });

  test('cancelling an outgoing response leaves the share and previews available', () async {
    var cancelled = false;
    var cancelNext = true;
    late HostServer activityHost;
    activityHost = await HostServer.start(shared.path, identity: identity,
      onDevicesChanged: () {
        if (!cancelNext) return;
        for (final session in activityHost.registry.sessions) {
          if (session.outgoing.isEmpty) continue;
          cancelNext = false;
          final transfer = session.outgoing.first;
          activityHost.registry.cancelOutgoing(session, transfer);
          cancelled = transfer.cancelled;
        }
      },
    );
    addTearDown(activityHost.stop);
    final viewer = await RemoteClient.join(
      PairingInfo(hosts: const ['127.0.0.1'], port: activityHost.port,
          code: activityHost.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
      'viewer',
    );
    addTearDown(viewer.close);
    final entry = (await viewer.list('')).single;
    final download = FileDownload(uri: viewer.secureDownloadUri(entry.path),
      headers: viewer.headers, entry: entry,
      directory: Directory(p.join(temp.path, 'cancelled')), newClient: viewer.newClient);
    await expectLater(download.run((_) {}).timeout(const Duration(seconds: 5)), throwsA(anything));
    expect(cancelled, isTrue);
    final session = activityHost.registry.sessions.single;
    expect(session.revoked, isFalse);
    expect(session.recentOutgoing.single.cancelled, isTrue);
    expect(session.recentOutgoing.single.sentFully, isFalse);
    expect(await status(viewer.secureFileUri('a.mp4'), viewer.previewHeaders), 200);
    expect(await status(viewer.secureDownloadUri('a.mp4'), viewer.headers), 200);
  });

  test('range requests reuse one outgoing session and controls sync over HTTPS', () async {
    final entry = (await client.list('')).single;
    final download = FileDownload(
      uri: client.secureDownloadUri(entry.path), headers: client.headers,
      entry: entry, directory: Directory(p.join(temp.path, 'resume')),
      newClient: client.newClient,
    );
    final transferHeaders = {
      ...client.headers,
      'x-devicestream-transfer-id': download.transferId,
      HttpHeaders.rangeHeader: 'bytes=0-3',
    };
    expect(await status(download.uri, transferHeaders), HttpStatus.partialContent);
    final session = server.registry.sessions.single;
    final transfer = session.outgoing.single;
    expect(transfer.sent, 4);
    expect(session.recentOutgoing, isEmpty);
    expect(await download.control('pause'), 'paused');
    expect(await status(download.uri, transferHeaders), HttpStatus.conflict);
    server.registry.resumeOutgoing(session, transfer);
    expect(await download.control(), 'ready');
    expect(await status(download.uri, {...transferHeaders, HttpHeaders.rangeHeader: 'bytes=4-9'}), HttpStatus.partialContent);
    expect(session.outgoing.single, same(transfer));
    expect(transfer.sent, 10);
    expect(session.recentOutgoing, isEmpty);
    expect(await download.control('complete'), 'sent');
    expect(session.outgoing, isEmpty);
    expect(session.recentOutgoing.single, same(transfer));
    expect(transfer.sentFully, isTrue);
  });

  test('accept consumes the request but selected files can download sequentially and resume', () async {
    final session = server.registry.sessions.first;
    final token = session.token;
    final first = await File(p.join(temp.path, 'first.pdf')).writeAsString('first');
    final second = await File(p.join(temp.path, 'second.pdf')).writeAsString('second');
    final skipped = await File(p.join(temp.path, 'skipped.pdf')).writeAsString('skipped');
    await server.offerFiles(session, [first.path, second.path, skipped.path], '3 files');
    final entries = await client.listTransferFiles();
    final selected = entries.where((entry) => entry.name != 'skipped.pdf').toList();
    final revision = client.transferOffer;
    await client.decideTransferOffer(revision, selected.map((entry) => entry.path).toList());
    expect(client.transferOffer, isEmpty);
    expect(session.transferItems, isEmpty);
    expect(await client.listTransferFiles(), isEmpty);
    expect(session.token, token);
    expect(await status(client.secureDownloadUri(entries.firstWhere((e) => e.name == 'skipped.pdf').path, offer: true), client.headers), 404);
    expect(receipts, isEmpty);
    for (final entry in selected) {
      final download = FileDownload(uri: client.secureDownloadUri(entry.path, offer: true),
        headers: client.headers, entry: entry, directory: temp, newClient: client.newClient);
      final headers = {...client.headers, 'x-devicestream-transfer-id': download.transferId};
      expect(await status(download.uri, {...headers, HttpHeaders.rangeHeader: 'bytes=0-1'}), 206);
      expect(await status(download.uri, {...headers, HttpHeaders.rangeHeader: 'bytes=2-'}), 206);
      expect(receipts, isEmpty);
      expect(await download.control('complete'), 'sent');
      expect(await status(download.uri, headers), 404);
    }
    expect(session.acceptedSends, isEmpty);
    expect(receipts.single.paths, {first.path, second.path});
    expect(receipts.single.allOffered, isFalse);
    expect(receipts.single.message, '2 files sent successfully.');
    await server.offerFiles(session, [first.path], 'new request');
    await client.ping();
    expect(client.transferOffer, isNot(revision));
    expect(client.transferOffer, isNotEmpty);
    expect(session.token, token);
  });

  test('decline removes only the reviewed request and does not disconnect', () async {
    final session = server.registry.sessions.first;
    final token = session.token;
    final file = await File(p.join(temp.path, 'offer.pdf')).writeAsString('file');
    await server.offerFiles(session, [file.path], 'first');
    final entry = (await client.listTransferFiles()).single;
    final old = client.transferOffer;
    await server.offerFiles(session, [file.path], 'second');
    await expectLater(client.decideTransferOffer(old, const []), throwsA(isA<RemoteException>()));
    await client.ping();
    expect(client.transferOffer, isNotEmpty);
    await client.decideTransferOffer(client.transferOffer, const []);
    expect(client.transferOffer, isEmpty);
    expect(session.transferItems, isEmpty);
    expect(session.acceptedSends, isEmpty);
    expect(session.token, token);
    expect(await status(client.secureDownloadUri(entry.path, offer: true), client.headers), 404);
    expect((await client.list('')).single.name, 'a.mp4');
  });

  test('direct send requires acceptance and decline clears public state for explicit resend', () async {
    final file = await File(p.join(temp.path, 'strict.pdf')).writeAsString('strict');
    final accepted = <bool>[];
    final declined = <bool>[];
    final host = await HostServer.start('', identity: identity, files: [file.path],
      forTransfer: true, requireAcceptance: true,
      onAccepted: (_, sharing) => accepted.add(sharing),
      onDeclined: (_, sharing) => declined.add(sharing));
    addTearDown(host.stop);
    final invite = PairingInfo(hosts: const ['127.0.0.1'], port: host.port,
      code: host.registry.inviteCode, name: 'host', fingerprint: identity.fingerprint);
    final receiver = await RemoteClient.join(invite, 'phone', deviceId: 'strict-phone');
    addTearDown(receiver.close);
    final first = (await receiver.listTransferFiles()).single;
    final revision = receiver.transferOffer;
    final session = host.registry.sessions.single;
    final token = session.token;
    expect(await status(receiver.secureDownloadUri(first.path, offer: true), receiver.headers), 403);
    await receiver.decideTransferOffer(revision, const []);
    expect(declined, [false]);
    expect(host.hasPublicOffer, isFalse);
    expect(session.transferItems, isEmpty);
    expect(receiver.transferOffer, isEmpty);
    await host.offerFiles(session, [file.path], 'again');
    final next = (await receiver.listTransferFiles()).single;
    expect(receiver.transferOffer, isNot(revision));
    await receiver.decideTransferOffer(receiver.transferOffer, [next.path]);
    expect(accepted, [false]);
    final download = FileDownload(uri: receiver.secureDownloadUri(next.path, offer: true),
      headers: receiver.headers, entry: next, directory: temp, newClient: receiver.newClient);
    expect(await status(download.uri, {...receiver.headers,
      'x-devicestream-transfer-id': download.transferId}), 200);
    expect(await download.control('complete'), 'sent');
    expect(session.token, token);
  });

  test('declining a public QR offer never restores it on rejoin', () async {
    final chosen = await File(p.join(temp.path, 'public.pdf')).writeAsString('public');
    final public = await HostServer.start('', identity: identity, files: [chosen.path], forTransfer: true);
    addTearDown(public.stop);
    final invite = PairingInfo(hosts: const ['127.0.0.1'], port: public.port,
      code: public.registry.inviteCode, name: 'sender', fingerprint: identity.fingerprint);
    final receiver = await RemoteClient.join(invite, 'receiver', deviceId: 'stable-receiver');
    addTearDown(receiver.close);
    await receiver.ping();
    final revision = receiver.transferOffer;
    expect(revision, isNotEmpty);
    final token = public.registry.sessions.single.token;
    await receiver.decideTransferOffer(revision, const []);
    expect(public.hasPublicOffer, isFalse);
    expect(public.registry.sessions.single.transferItems, isEmpty);
    final rejoined = await RemoteClient.join(invite, 'receiver', deviceId: 'stable-receiver');
    addTearDown(rejoined.close);
    await rejoined.ping();
    expect(rejoined.transferOffer, isEmpty);
    expect(public.registry.sessions.single.token, token);
    await public.offerFiles(public.registry.sessions.single, [chosen.path], 'new send');
    await rejoined.ping();
    expect(rejoined.transferOffer, isNotEmpty);
    expect(rejoined.transferOffer, isNot(revision));
  });

  test('a two-file send keeps both entries and allows sequential downloads', () async {
    final session = server.registry.sessions.first;
    final first = await File(p.join(temp.path, 'first.pdf')).writeAsString('first');
    final second = await File(p.join(temp.path, 'second.pdf')).writeAsString('second');
    await server.offerFiles(session, [first.path, second.path], '2 selected files');
    expect(session.transferItems, ['first.pdf', 'second.pdf']);
    final entries = await client.listTransferFiles();
    expect(entries.map((entry) => entry.name), containsAll(['first.pdf', 'second.pdf']));
    expect(entries.length, 2);
    for (final entry in entries) {
      expect(await status(client.secureDownloadUri(entry.path, offer: true), client.headers), 200);
    }
    expect(session.outgoing, isEmpty);
    expect(session.recentOutgoing.where((item) => item.sentFully).map((item) => item.name),
      containsAll(['first.pdf', 'second.pdf']));
  });

  test('withdrawing a public send invalidates its QR and old file paths but preserves the connection', () async {
    final chosen = await File(p.join(temp.path, 'send.pdf')).writeAsString('send');
    final public = await HostServer.start('', identity: identity, files: [chosen.path], forTransfer: true);
    addTearDown(public.stop);
    final invite = PairingInfo(hosts: const ['127.0.0.1'], port: public.port,
      code: public.registry.inviteCode, name: 'sender', fingerprint: identity.fingerprint);
    final receiver = await RemoteClient.join(invite, 'receiver');
    addTearDown(receiver.close);
    await receiver.ping();
    expect(receiver.transferOffer, isNotEmpty);
    expect(await receiver.list(''), isEmpty);
    final entry = (await receiver.listTransferFiles()).single;
    final token = public.registry.sessions.single.token;
    public.clearOffers();
    await receiver.ping();
    expect(receiver.transferOffer, isEmpty);
    expect(await receiver.listTransferFiles(), isEmpty);
    expect(public.registry.sessions.single.token, token);
    expect(public.registry.isInvite(invite.code), isFalse);
    expect(await status(receiver.secureDownloadUri(entry.path, offer: true), receiver.headers), 404);
    expect(public.registry.sessions.single.outgoing, isEmpty);
  });

  test('targeted send preserves the watch list and is private to the chosen device', () async {
    final second = await RemoteClient.join(
      PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
        code: server.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
      'second viewer',
    );
    addTearDown(second.close);
    final session = server.registry.sessions.first;
    final originalToken = session.token;
    final selected = await File(p.join(temp.path, 'offered.mp3')).writeAsString('music');
    await server.offerFiles(session, [selected.path], 'one track');
    expect(session.transferItems, ['offered.mp3']);
    expect(server.registry.sessions.last.transferItems, isEmpty);
    await client.ping();
    expect(client.transferOffer, isNotEmpty);
    expect((await client.list('')).single.name, 'a.mp4');
    expect(await status(client.secureFileUri('a.mp4'), client.previewHeaders), 200);
    final entry = (await client.listTransferFiles()).single;
    expect(entry.name, 'offered.mp3');
    expect(entry.transferOffer, isTrue);
    expect(await status(client.secureDownloadUri(entry.path, offer: true), client.headers), 200);
    expect(await second.listTransferFiles(), isEmpty);
    expect(await status(second.secureDownloadUri(entry.path, offer: true), second.headers), 404);
    server.registry.setDeviceDownloads(session, false);
    expect(await status(client.secureDownloadUri(entry.path, offer: true), client.headers), 403);
    server.registry.setDeviceDownloads(session, true);
    server.clearOffers();
    expect(session.transferItems, isEmpty);
    expect(session.token, originalToken);
    expect(await client.listTransferFiles(), isEmpty);
    expect(await status(client.secureDownloadUri(entry.path, offer: true), client.headers), 404);
    expect(await status(client.secureFileUri('a.mp4'), client.previewHeaders), 200);
  });

  test('Watch and Transfers share a single authenticated connection', () async {
    final connections = ConnectionsController();
    addTearDown(connections.dispose);
    var attempts = 0;
    Future<RemoteClient> pair() {
      attempts++;
      return RemoteClient.join(
        PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
          code: server.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
        'shared pipeline',
      );
    }
    final results = await Future.wait([
      connections.connect(identity.fingerprint, pair),
      connections.connect(identity.fingerprint, pair),
    ]);
    expect(identical(results[0], results[1]), isTrue);
    expect(identical(await connections.connect(identity.fingerprint, pair), results.first), isTrue);
    expect(attempts, 1);
    expect(connections.items, hasLength(1));
    expect(await status(results.first.secureFileUri('a.mp4'), results.first.previewHeaders), 200);
  });

  test('common music file extensions are detected as audio', () {
    for (final name in ['music.MP3', 'track.m4a', 'audio.opus', 'song.flac', 'voice.amr', 'music.wma']) {
      expect(mediaKindFor(name), MediaKind.audio);
    }
    expect(mediaKindFor('movie.mp4'), MediaKind.video);
  });

  test('lists shared files', () async {
    final entries = await client.list('');
    expect(entries.map((e) => e.name), ['a.mp4']);
    expect(entries.single.size, 10);
  });

  test('rejects requests without the token', () async {
    expect(await status(client.secureFileUri('a.mp4'), {}), 401);
  });

  test('blocks paths outside the shared folder', () async {
    expect(await status(client.secureFileUri('../secret.txt'), client.headers), 404);
  });

  test('parses byte ranges', () {
    expect(ByteRange.parse('bytes=2-5', 10)!.length, 4);
    expect(ByteRange.parse('bytes=-3', 10)!.start, 7);
    expect(ByteRange.parse('bytes=20-', 10)!.isSatisfiable, isFalse);
    expect(ByteRange.parse('junk', 10), isNull);
  });

  test('per-device and global download permissions are enforced without blocking updated viewers', () async {
    final second = await RemoteClient.join(
      PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
          code: server.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
      'second',
    );
    addTearDown(second.close);
    final firstSession = server.registry.sessions.first;
    server.registry.setDeviceDownloads(firstSession, false);
    await client.ping();
    await second.ping();
    expect(client.downloadsAllowed.value, isFalse);
    expect(second.downloadsAllowed.value, isTrue);
    expect(await status(client.secureDownloadUri('a.mp4'), client.headers), 403);
    // A legacy file-saving request cannot bypass the download restriction.
    expect(await status(client.secureFileUri('a.mp4'), client.headers), 403);
    expect(await status(client.secureFileUri('a.mp4'), client.previewHeaders), 200);
    final http = HttpClient();
    try {
      final request = await http.getUrl(client.fileUri('a.mp4'));
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=2-5');
      final response = await request.close();
      expect(response.statusCode, 206);
      expect(await response.transform(utf8.decoder).join(), '2345');
    } finally {
      http.close(force: true);
    }
    expect(await status(second.secureDownloadUri('a.mp4'), second.headers), 200);
    await File(p.join(shared.path, 'notes.txt')).writeAsString('private');
    expect(await status(client.secureFileUri('notes.txt'), client.previewHeaders), 403);

    server.registry.setAllowDownloads(false);
    await second.ping();
    expect(second.downloadsAllowed.value, isFalse);
    expect(await status(second.secureDownloadUri('a.mp4'), second.headers), 403);
    server.registry.setAllowDownloads(true);
    await second.ping();
    expect(second.downloadsAllowed.value, isTrue);
    expect(await status(client.secureDownloadUri('a.mp4'), client.headers), 403);

    server.registry.setDeviceDownloads(firstSession, true);
    await client.ping();
    expect(client.downloadsAllowed.value, isTrue);
    expect(await status(client.secureDownloadUri('a.mp4'), client.headers), 200);
  });

  test('joining a view-only share starts with downloads disabled', () async {
    server.registry.setAllowDownloads(false);
    final viewer = await RemoteClient.join(
      PairingInfo(hosts: const ['127.0.0.1'], port: server.port,
          code: server.registry.inviteCode, name: 'test', fingerprint: identity.fingerprint),
      'late viewer',
    );
    addTearDown(viewer.close);
    expect(viewer.downloadsAllowed.value, isFalse);
    expect(await status(viewer.secureDownloadUri('a.mp4'), viewer.headers), 403);
  });

  test('downloads without overwriting', () async {
    final entry = (await client.list('')).single;
    final out = Directory(p.join(temp.path, 'out'));
    FileDownload download() => FileDownload(
          uri: client.secureDownloadUri(entry.path),
          headers: client.headers,
          entry: entry,
          directory: out,
          newClient: client.newClient,
        );

    final first = await download().run((_) {});
    expect(await File(first).readAsString(), '0123456789');

    // A second copy must not overwrite the first.
    final second = await download().run((_) {});
    expect(p.basename(second), 'a (1).mp4');
  });

  test('gives access only when the user allows it', () async {
    for (final allow in [true, false]) {
      final host = await HostServer.start(
        shared.path,
        identity: identity,
        approve: (_, _) async => allow,
      );
      final device = NearbyDevice(
        address: '127.0.0.1',
        port: host.port,
        name: 'phone',
        fingerprint: identity.fingerprint,
      );
      final result = RemoteClient.request(device, 'laptop');
      if (allow) {
        final viewer = await result;
        expect(await viewer.list(''), hasLength(1));
        viewer.close();
      } else {
        await expectLater(result, throwsA(isA<RemoteException>()));
      }
      await host.stop();
    }
  });

  test('a viewer that leaves is no longer shown as active', () async {
    expect(server.registry.sessions.single.isActive, isTrue);
    await client.leave();
    expect(server.registry.sessions.single.isActive, isFalse);
  });

  test('no more devices than the limit can connect', () async {
    final small = await HostServer.start(
      shared.path,
      identity: identity,
      maxDevices: () => 1,
    );
    addTearDown(small.stop);
    final invite = PairingInfo(
      hosts: const ['127.0.0.1'],
      port: small.port,
      code: small.registry.inviteCode,
      name: 'test',
      fingerprint: identity.fingerprint,
    );
    final first = await RemoteClient.join(invite, 'first');
    addTearDown(first.close);
    await expectLater(
      RemoteClient.join(invite, 'second'),
      throwsA(
        isA<RemoteException>().having(
          (e) => e.message,
          'message',
          RemoteException.limitMessage,
        ),
      ),
    );

    // A place is free again once the first device leaves.
    await first.leave();
    final second = await RemoteClient.join(invite, 'second');
    addTearDown(second.close);
    await expectLater(
      first.ping(),
      throwsA(
        isA<RemoteException>().having((e) => e.limitReached, 'full', true),
      ),
    );
  });

  test('chosen files are the only ones shared', () async {
    final chosen = await HostServer.start(
      '',
      identity: identity,
      files: [p.join(temp.path, 'secret.txt')],
    );
    addTearDown(chosen.stop);
    final viewer = await RemoteClient.join(
      PairingInfo(
        hosts: const ['127.0.0.1'],
        port: chosen.port,
        code: chosen.registry.inviteCode,
        name: 'test',
        fingerprint: identity.fingerprint,
      ),
      'viewer',
    );
    addTearDown(viewer.close);
    expect((await viewer.list('')).map((e) => e.name), ['secret.txt']);
    expect(await viewer.readText('secret.txt'), 'private');
    await expectLater(
      viewer.readText('a.mp4'),
      throwsA(isA<RemoteException>()),
    );
  });

  test('a removed device loses access and the code changes', () async {
    final oldCode = server.registry.inviteCode;
    server.registry.revoke(server.registry.sessions.single);
    await expectLater(
      client.list(''),
      throwsA(
        isA<RemoteException>().having((e) => e.accessRemoved, 'removed', true),
      ),
    );
    expect(server.registry.inviteCode, isNot(oldCode));
  });

  test('allows only local and VPN addresses', () {
    expect(isAllowedAddress('192.168.1.4', allowVpn: false), isTrue);
    expect(isAllowedAddress('8.8.8.8', allowVpn: true), isFalse);
    expect(isAllowedAddress('100.90.1.2', allowVpn: false), isFalse);
    expect(isAllowedAddress('100.90.1.2', allowVpn: true), isTrue);
  });

  test('cleans file names from other devices', () {
    expect(safeFileName('../../a.txt'), '.._.._a.txt');
    expect(safeFileName('..'), 'file');
  });

  test('the player proxy serves byte ranges', () async {
    final http = HttpClient();
    final request = await http.getUrl(client.fileUri('a.mp4'));
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=2-5');
    final response = await request.close();
    expect(response.statusCode, 206);
    expect(await response.transform(utf8.decoder).join(), '2345');
    http.close();
  });

  test('refuses a host with a different certificate', () async {
    final http = newPinnedClient('0' * 64);
    await expectLater(
      http.getUrl(client.secureFileUri('a.mp4')),
      throwsA(isA<HandshakeException>()),
    );
    http.close(force: true);
  });

  test('receives a share sent after scanning', () async {
    final receiver = await OfferReceiver.start(identity);
    const share = PairingInfo(
      hosts: ['192.168.1.5'],
      port: 4000,
      code: 'abc',
      name: 'phone',
      fingerprint:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    );
    await sendOffer(receiver.info(const ['127.0.0.1']), share);
    expect((await receiver.offer).code, 'abc');
    await receiver.stop();
  });

  test('pairing link survives a round trip', () {
    const info = PairingInfo(
      hosts: ['192.168.1.5', '10.0.0.2'],
      port: 4000,
      code: 'abc=',
      name: 'My PC',
      fingerprint:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
    );
    final parsed = PairingInfo.tryParse(info.encode())!;
    expect(parsed.hosts, info.hosts);
    expect(parsed.code, info.code);
    expect(parsed.name, info.name);
    expect(PairingInfo.tryParse('https://example.com'), isNull);
  });
}
