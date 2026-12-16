import 'package:device_stream/models/pairing_info.dart';
import 'package:device_stream/models/receive_info.dart';
import 'package:device_stream/ui/screens/scan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fingerprint = List.filled(64, 'a').join();
  final receiver = ReceiveInfo(hosts: ['192.168.1.2'], port: 1234,
    key: 'test-receiver', fingerprint: fingerprint).encode();
  final sender = PairingInfo(hosts: ['192.168.1.3'], port: 1234,
    code: 'test-sender', name: 'PC', fingerprint: fingerprint).encode();

  test('wrong transfer QR directs the user to the correct scan action', () {
    expect(rejectedQrMessage(receiver, ScanPurpose.receiveFiles),
      'Receiver QR detected. Use Scan to send.');
    expect(rejectedQrMessage(sender, ScanPurpose.sendFiles),
      'Sender QR detected. Use Scan to receive.');
  });

  test('unrelated codes and other scanners keep the generic error', () {
    for (final purpose in ScanPurpose.values) {
      expect(rejectedQrMessage('https://example.com', purpose),
        'This is not the right DeviceStream code.');
    }
    expect(rejectedQrMessage(receiver, ScanPurpose.general),
      'This is not the right DeviceStream code.');
  });
}
