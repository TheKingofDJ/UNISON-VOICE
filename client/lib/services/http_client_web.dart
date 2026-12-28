import 'package:http/browser_client.dart' as browser;
import 'package:http/http.dart' as http;

/// Web: the __Host- session cookie must ride every cross-origin API call
/// (app on :8100, API on :8000) — XHR needs withCredentials for that.
http.Client createHttpSessionClient() => browser.BrowserClient()..withCredentials = true;
