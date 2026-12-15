import 'package:device_stream/controllers/ecosystem_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only ordinary HTTP(S) links are classified as links', () {
    expect(isEcosystemLink('https://example.com/path?q=1'), isTrue);
    expect(isEcosystemLink('http://example.com'), isTrue);
    expect(isEcosystemLink('https://user:pass@example.com'), isFalse);
    expect(isEcosystemLink('javascript:alert(1)'), isFalse);
    expect(isEcosystemLink('https://example.com two words'), isFalse);
  });
  test('automatic clipboard filter skips common OTP and password patterns', () {
    expect(isSensitiveClipboard('123456'), isTrue);
    expect(isSensitiveClipboard('Password: example'), isTrue);
    expect(isSensitiveClipboard('Computer network notes'), isFalse);
  });
}
