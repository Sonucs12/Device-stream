import 'package:device_stream/host/session_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('expired peer releases active transport while preserving resumable bytes', () {
    var changes = 0;
    final registry = SessionRegistry(() => changes++);
    final peer = registry.add('Phone', '192.168.1.2')!;
    final other = registry.add('PC', '192.168.1.3')!;
    final transfer = OutgoingTransfer(name: 'video.mp4', total: 100, sent: 25, id: 'transfer');
    transfer.streaming = true;
    peer.outgoing.add(transfer);
    peer.streams = 2;
    peer.previews = 1;
    peer.lastSeen = DateTime.now().subtract(const Duration(seconds: 20));
    final previous = peer.linkGeneration;
    registry.expireInactive();
    expect(peer.isActive, isFalse);
    expect(peer.streams, 0);
    expect(peer.previews, 0);
    expect(peer.linkGeneration, previous + 1);
    expect(transfer.state, 'interrupted');
    expect(transfer.sent, 25);
    expect(peer.outgoing, [transfer]);
    expect(other.isActive, isTrue);
    final notifications = changes;
    registry.expireInactive();
    expect(changes, notifications);
    expect(registry.add('Phone', '192.168.1.2'), same(peer));
    expect(peer.isActive, isTrue);
    registry.markNetworkLost();
    expect(registry.activeCount, 0);
    expect(registry.hasLiveViewers, isFalse);
  });

  test('pause, resume and cancel preserve one outgoing session', () {
    final registry = SessionRegistry(() {});
    final device = registry.add('Receiver', '127.0.0.1')!;
    final other = registry.add('Other', '127.0.0.2')!;
    final transfer = OutgoingTransfer(name: 'video.mp4', total: 100, sent: 25, id: 'transfer', sourceKey: 'video');
    final unrelated = OutgoingTransfer(name: 'video.mp4', total: 100, sent: 5, id: 'transfer');
    device.outgoing.add(transfer);
    other.outgoing.add(unrelated);
    transfer.streaming = true;
    registry.pauseOutgoing(device, transfer);
    expect(transfer.state, 'paused');
    expect(transfer.sent, 25);
    expect(device.outgoing, [transfer]);
    expect(device.recentOutgoing, isEmpty);
    registry.resumeOutgoing(device, transfer);
    expect(transfer.state, 'ready');
    expect(registry.findOutgoing(device, 'transfer'), same(transfer));
    registry.cancelOutgoing(device, transfer);
    expect(device.outgoing, isEmpty);
    expect(device.recentOutgoing, [transfer]);
    expect(transfer.state, 'cancelled');
    expect(registry.findOutgoing(other, 'transfer'), same(unrelated));
    expect(unrelated.cancelled, isFalse);
    registry.cancelOutgoing(device, transfer);
    expect(device.recentOutgoing, hasLength(1));
  });
}
