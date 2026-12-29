/// Single source for the backend origin. Override per build with
/// --dart-define=UNISON_API_HOST=host:port and
/// --dart-define=UNISON_API_SCHEME=https (demo/deploy); defaults are local
/// dev over http. https implies wss for the WebSocket.
const apiHost = String.fromEnvironment(
  'UNISON_API_HOST',
  defaultValue: 'localhost:8000',
);

const _schemeRaw = String.fromEnvironment(
  'UNISON_API_SCHEME',
  defaultValue: 'http',
);

/// Normalized once; anything but http/https fails loudly instead of
/// silently downgrading an https deployment to plaintext.
final apiScheme = () {
  final s = _schemeRaw.trim().toLowerCase();
  if (s != 'http' && s != 'https') {
    throw ArgumentError(
        'UNISON_API_SCHEME must be http or https, got: "$_schemeRaw"');
  }
  return s;
}();

final wsScheme = apiScheme == 'https' ? 'wss' : 'ws';

final Uri apiBaseUrl = Uri.parse('$apiScheme://$apiHost');
final Uri wsTranslateUrl = Uri.parse('$wsScheme://$apiHost/ws/translate');
final Uri healthUrl = Uri.parse('$apiScheme://$apiHost/health');
