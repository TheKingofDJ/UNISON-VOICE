import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'device_identity.dart';
import 'http_client_io.dart'
    if (dart.library.js_interop) 'http_client_web.dart';

/// Account session client. The token rides the X-Session-Token header
/// (mobile: secure storage; web: the browser also holds the HttpOnly cookie).
/// An expired/missing session NEVER blocks speaking — the speech pipeline
/// uses the device token and the offline engine (Phase 3 design §2).
class AuthService {
  AuthService({required this.baseUrl, KeyValueStore? storage, http.Client? httpClient, bool? webCookieSession})
      : _storage = storage ?? SecureKeyValueStore(),
        _http = httpClient ?? createHttpSessionClient(),
        webCookieSession = webCookieSession ?? kIsWeb;

  final String baseUrl;
  final KeyValueStore _storage;
  final http.Client _http;

  /// Web: the __Host- cookie carries the session (no stored token needed).
  final bool webCookieSession;

  static const _tokenKey = 'account_session_token';
  static const _pendingKey = 'pending_session_revocations';

  /// Queue entry for a web session: the HttpOnly cookie carries the token,
  /// so only "revoke whatever the cookie says" can be remembered.
  static const _cookieSession = '';

  String? _cachedToken;

  /// Web: scripts cannot see the cookie, so this is what [me] last learned.
  bool _webSessionLive = false;
  Future<List<String>>? _pendingLoad;
  Future<void>? _flushing;

  Future<bool> get hasSession async =>
      (_cachedToken ?? await _storage.read(_tokenKey)) != null;

  Future<Map<String, String>> _headers() async {
    final token = _cachedToken ?? await _storage.read(_tokenKey);
    return {
      if (token != null) 'X-Session-Token': token,
      if (!webCookieSession) 'X-Client': 'mobile', // ask for the body token
      'content-type': 'application/json',
    };
  }

  Future<AuthResult> login(String username, String password) async {
    if (!await _oldSessionsSettled()) return AuthResult.failure('offline');
    return _send('/auth/login', {
      'username': username,
      'password': password,
    }, expectBody: true);
  }

  Future<AuthResult> signup(String username, String password, String inviteCode) async {
    if (!await _oldSessionsSettled()) return AuthResult.failure('offline');
    return _send('/auth/signup', {
      'username': username,
      'password': password,
      'invite_code': inviteCode,
      'adult': true,
    }, expectBody: true);
  }

  /// Logs out locally at once. The server session is queued for revocation
  /// BEFORE the token is dropped, so neither being offline nor an app kill
  /// leaves it valid until its TTL — the next contact revokes it.
  Future<void> logout() async {
    final token = _cachedToken ?? await _storage.read(_tokenKey);
    final pending = await _pending();
    for (final session in [
      if (token != null) token,
      if (webCookieSession) _cookieSession,
    ]) {
      if (!pending.contains(session)) pending.add(session);
    }
    await _savePending(pending);
    await _clearToken();
    await flushPendingRevocations();
  }

  /// Revokes every session that was logged out while offline. Called on each
  /// contact with the server; concurrent calls share one run.
  Future<void> flushPendingRevocations() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    try {
      final pending = await _pending();
      // Re-checked each round: a logout may add its session meanwhile.
      while (pending.isNotEmpty) {
        final session = pending.first;
        final response = await _http.post(
          Uri.parse('$baseUrl/auth/logout'),
          headers: {
            if (session != _cookieSession) 'X-Session-Token': session,
            'content-type': 'application/json',
          },
        ).timeout(const Duration(seconds: 5));
        // Only the endpoint's own answer counts — a captive portal says 200.
        if (response.statusCode != 204) return;
        pending.remove(session);
        await _savePending(pending);
      }
    } on Exception {
      // Still offline: the queue stays for the next contact.
    }
  }

  /// Mobile: queued tokens are revoked in the background, nothing waits.
  /// Web: a logged-out cookie that is still live must not be used again, and
  /// a new login must not be revoked in its place — so the queue goes first.
  Future<bool> _oldSessionsSettled() async {
    final flush = flushPendingRevocations();
    if (!webCookieSession) return true;
    await flush;
    return (await _pending()).isEmpty;
  }

  Future<List<String>> _pending() => _pendingLoad ??= _loadPending();

  Future<List<String>> _loadPending() async {
    try {
      final stored = await _storage.read(_pendingKey);
      return stored == null
          ? []
          : (jsonDecode(stored) as List).cast<String>().toList();
    } on Exception {
      return []; // unreadable queue: sessions still end with their TTL
    }
  }

  Future<void> _savePending(List<String> pending) => pending.isEmpty
      ? _storage.delete(_pendingKey)
      : _storage.write(_pendingKey, jsonEncode(pending));

  Future<String?> me() async {
    if (!await _oldSessionsSettled()) return null; // logged out, still offline
    final token = _cachedToken ?? await _storage.read(_tokenKey);
    // Web: the __Host- cookie carries the session even without a stored
    // token — ask the server. Mobile: no token means no session.
    if (token == null && !webCookieSession) return null;
    try {
      final response = await _http.get(
        Uri.parse('$baseUrl/auth/me'),
        headers: await _headers(),
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        _webSessionLive = true;
        return jsonDecode(response.body)['username'] as String;
      }
      if (response.statusCode == 401) {
        await _clearToken(); // expired/revoked: degrade to offline silently.
      }
      return null;
    } on Exception {
      return null; // offline: keep the stored token, stay usable offline.
    }
  }

  /// A single-use ticket that opens one WebSocket session for the account.
  /// Null without an account or on any failure — the device token is the
  /// fallback, and speaking must not wait long for this.
  Future<String?> wsTicket() async {
    if (webCookieSession ? !_webSessionLive : !await hasSession) return null;
    try {
      final response = await _http.post(
        Uri.parse('$baseUrl/auth/ws-ticket'),
        headers: await _headers(),
      ).timeout(const Duration(seconds: 2));
      if (response.statusCode != 200) return null;
      return (jsonDecode(response.body) as Map<String, dynamic>)['ticket'] as String?;
    } on Exception {
      return null;
    }
  }

  /// Self-service account deletion (server confirms the password).
  /// Returns null on success, or the reason ('invalid_credentials',
  /// 'rate_limited', 'offline') so the UI can keep local data and say why.
  Future<String?> deleteAccount(String username, String password) async {
    try {
      final response = await _http.post(
        Uri.parse('$baseUrl/auth/me/delete'),
        headers: await _headers(),
        body: jsonEncode({'username': username, 'password': password}),
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        await _clearToken();
        return null;
      }
      final detail = response.body.isNotEmpty
          ? (jsonDecode(response.body)['detail']?.toString() ?? '')
          : '';
      return detail.isEmpty ? 'error' : detail;
    } on Exception {
      return 'offline'; // keep everything; the user retries when online
    }
  }

  /// Server-side consent choices for the signed-in account.
  /// Returns null when offline/unauthenticated — a null result must never be
  /// read as consent (never assume consent).
  Future<List<Map<String, dynamic>>?> fetchConsents() async {
    try {
      final response = await _http.get(
        Uri.parse('$baseUrl/auth/consents'),
        headers: await _headers(),
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body)['consents'] as List;
        return list.cast<Map<String, dynamic>>();
      }
      return null;
    } on Exception {
      return null;
    }
  }

  /// Pushes the current choices to the account. False = retry later.
  Future<bool> saveConsents(List<Map<String, dynamic>> consents) async {
    try {
      final response = await _http.put(
        Uri.parse('$baseUrl/auth/consents'),
        headers: await _headers(),
        body: jsonEncode({'consents': consents}),
      ).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } on Exception {
      return false;
    }
  }

  Future<AuthResult> reset(String username, String resetCode, String newPassword) async {
    return _send('/auth/reset', {
      'username': username,
      'reset_code': resetCode,
      'new_password': newPassword,
    });
  }

  Future<AuthResult> _send(String path, Map<String, dynamic> body,
      {bool expectBody = false}) async {
    try {
      final response = await _http.post(
        Uri.parse('$baseUrl$path'),
        headers: await _headers(),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 10));
      final detail = response.body.isNotEmpty
          ? (jsonDecode(response.body)['detail']?.toString() ?? '')
          : '';
      if (response.statusCode == 200 || response.statusCode == 201) {
        if (kIsWeb) {
          // Web: the HttpOnly __Host- cookie carries the session; the body
          // must not expose the token to JS.
          return AuthResult.ok();
        }
        final token = jsonDecode(response.body)['session_token'] as String?;
        if (token != null) {
          _cachedToken = token;
          await _storage.write(_tokenKey, token);
        }
        return AuthResult.ok();
      }
      return AuthResult.failure(detail.isEmpty ? 'error' : detail);
    } on Exception {
      return AuthResult.failure('offline');
    }
  }

  Future<void> _clearToken() async {
    _cachedToken = null;
    _webSessionLive = false;
    await _storage.delete(_tokenKey);
  }
}

class AuthResult {
  AuthResult.ok() : error = null;
  AuthResult.failure(this.error);

  /// Server error detail ('invalid_credentials', 'rate_limited', 'offline' …).
  final String? error;

  bool get isOk => error == null;
}
