/// Single source for the backend origin. Override per build with
/// --dart-define=UNISON_API_HOST=host:port and
/// --dart-define=UNISON_API_SCHEME=https (demo/deploy); defaults are local
/// dev over http. https implies wss for the WebSocket.
const apiHost = String.fromEnvironment(
  'UNISON_API_HOST',
  defaultValue: 'localhost:8000',
);

const apiScheme = String.fromEnvironment(
  'UNISON_API_SCHEME',
  defaultValue: 'http',
);

final wsScheme = apiScheme == 'https' ? 'wss' : 'ws';

final Uri apiBaseUrl = Uri.parse('$apiScheme://$apiHost');
final Uri wsTranslateUrl = Uri.parse('$wsScheme://$apiHost/ws/translate');
final Uri healthUrl = Uri.parse('$apiScheme://$apiHost/health');
