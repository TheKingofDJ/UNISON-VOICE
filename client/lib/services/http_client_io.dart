import 'package:http/http.dart' as http;

/// Native: a plain client; credentials live in secure storage, not cookies.
http.Client createHttpSessionClient() => http.Client();
