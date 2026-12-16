import 'package:device_stream/host/session_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
