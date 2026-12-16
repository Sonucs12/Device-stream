import 'package:device_stream/core/offer_prompt_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only new requests prompt; cleared or repeated revisions do not', () {
    final gate = OfferPromptGate();
    expect(gate.claim('pc', ''), isFalse);
    expect(gate.claim('pc', 'first'), isTrue);
    expect(gate.claim('pc', 'first'), isFalse);
    expect(gate.claim('pc', ''), isFalse);
    expect(gate.claim('pc', 'first'), isFalse);
    expect(gate.claim('pc', 'second'), isTrue);
    expect(gate.claim('phone', 'second'), isTrue);
  });
  test('deferred prompt can be claimed when page becomes visible', () {
    final gate = OfferPromptGate();
    expect(gate.claim('pc', 'request'), isTrue);
    gate.release('pc', 'request');
    expect(gate.claim('pc', 'request'), isTrue);
  });
}
