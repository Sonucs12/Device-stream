import 'dart:io';
import 'package:device_stream/core/update_errors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('native Windows DNS failure has a short friendly message', () {
    final message = updateErrorMessage(StateError('Could not check for updates: Network(Http(Io(Os { code: 11001, message: "No such host is known." })))'));
    expect(message, 'Could not reach the update server. Check your internet and try again.');
    expect(message, isNot(contains('11001')));
    expect(updateErrorMessage(const SocketException('No connection')), message);
  });
  test('installation errors preserve cached update retry guidance', () {
    expect(updateErrorMessage(StateError('internal installer trace'), installing: true, cached: true),
      'Could not install the update. Your download is saved; try again.');
    expect(updateErrorMessage(StateError('checksum mismatch')), contains('verified'));
    expect(updateErrorMessage(StateError('disk full')), contains('storage'));
  });
}
