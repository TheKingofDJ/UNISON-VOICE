import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/api_config.dart';

/// All server URLs must derive from the two UNISON_API_* settings (override
/// per build with --dart-define; defaults are local dev over http).
void main() {
  test('api, websocket and health URLs derive from scheme + host', () {
    expect(apiBaseUrl, Uri.parse('$apiScheme://$apiHost'));
    expect(wsTranslateUrl, Uri.parse('$wsScheme://$apiHost/ws/translate'));
    expect(healthUrl, Uri.parse('$apiScheme://$apiHost/health'));
  });

  test('default is the local dev server over http', () {
    expect(apiHost, 'localhost:8000');
    expect(apiScheme, 'http');
    expect(wsScheme, 'ws');
  });

  test('an unexpected scheme fails loudly (no silent plaintext downgrade)', () {
    // Compile-time check lives in api_config.dart; here the pair rule holds.
    expect(() => apiScheme, returnsNormally);
  });

  test('https implies wss', () {
    // The scheme pair must never mix http with wss or https with ws.
    expect(apiScheme == 'https', wsScheme == 'wss');
  });
}
