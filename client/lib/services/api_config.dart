/// Single source for the backend origin. Override per build with
/// --dart-define=UNISON_API_HOST=host:port (demo/deploy); default local dev.
const apiHost = String.fromEnvironment(
  'UNISON_API_HOST',
  defaultValue: 'localhost:8000',
);

final Uri apiBaseUrl = Uri.parse('http://$apiHost');
final Uri wsTranslateUrl = Uri.parse('ws://$apiHost/ws/translate');
final Uri healthUrl = Uri.parse('http://$apiHost/health');
