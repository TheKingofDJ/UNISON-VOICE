import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
  String? _cachedToken;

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
    return _send('/auth/login', {
      'username': username,
      'password': password,
    }, expectBody: true);
  }

  Future<AuthResult> signup(String username, String password, String inviteCode) async {
    return _send('/auth/signup', {
      'username': username,
      'password': password,
      'invite_code': inviteCode,
      'adult': true,
    }, expectBody: true);
  }

  Future<void> logout() async {
    try {
      await _http.post(
        Uri.parse('$baseUrl/auth/logout'),
        headers: await _headers(),
      );
    } on Exception {
      // Offline: revoke locally regardless; the server session expires anyway.
    }
    await _clearToken();
  }

  Future<String?> me() async {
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
