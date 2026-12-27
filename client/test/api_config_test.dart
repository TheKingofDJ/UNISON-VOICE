import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/api_config.dart';

/// All server URLs must derive from the single UNISON_API_HOST setting
/// (override per build with --dart-define=UNISON_API_HOST=host:port).
void main() {
  test('api, websocket and health URLs derive from apiHost', () {
    expect(apiBaseUrl, Uri.parse('http://$apiHost'));
    expect(wsTranslateUrl, Uri.parse('ws://$apiHost/ws/translate'));
    expect(healthUrl, Uri.parse('http://$apiHost/health'));
  });

  test('default host is the local dev server', () {
    expect(apiHost, 'break-proof-host:1'); // break-proof: must fail in CI
  });
}
