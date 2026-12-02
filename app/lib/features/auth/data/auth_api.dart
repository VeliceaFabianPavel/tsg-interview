import 'package:flutter/foundation.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/network/json_http_client.dart';
import '../domain/account.dart';

/// Tokens of one session, as issued by the server.
@immutable
class SessionTokens {
  const SessionTokens({
    required this.accessToken,
    required this.accessExpiresAt,
    this.refreshToken,
  });

  /// Short-lived (15 minutes) bearer token. Kept in memory only.
  final String accessToken;
  final DateTime accessExpiresAt;

  /// Long-lived, single-use token that obtains the next pair. Only native
  /// clients receive it; the web build gets it as an HttpOnly cookie that
  /// script cannot read.
  final String? refreshToken;
}

/// A signed-in session: who, and with which tokens.
typedef AuthResult = ({User user, SessionTokens tokens});

/// A WebAuthn ceremony started by the server: its id and the options to
/// pass to the authenticator (`PublicKeyCredentialCreationOptionsJSON` or
/// `PublicKeyCredentialRequestOptionsJSON`).
typedef PasskeyCeremony = ({String ceremonyId, Map<String, dynamic> publicKey});

/// The HTTP contract of the Dispatch account server (`/api/v1`).
///
/// Every request carries `X-Dispatch-Client`. Besides telling the server how
/// to hand out the refresh token, the custom header makes any cross-site
/// request a CORS "preflighted" one, which the server refuses for unknown
/// origins: a cheap and solid CSRF defence.
class AuthApi {
  AuthApi(this._http, {required Uri baseUrl, required this.isWeb, required this._now})
    : _base = baseUrl;

  final JsonHttpClient _http;
  final Uri _base;
  final bool isWeb;
  final DateTime Function() _now;

  Map<String, String> _headers([String? accessToken]) => {
    'X-Dispatch-Client': isWeb ? 'web' : 'native',
    if (accessToken != null) 'Authorization': 'Bearer $accessToken',
  };

  Future<AuthResult> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final response = await _http.send(
      'POST',
      _base.resolve('auth/register'),
      headers: _headers(),
      body: {'email': email, 'password': password, 'displayName': displayName},
    );
    return _authResult(response.object);
  }

  Future<AuthResult> signIn({required String email, required String password}) async {
    final response = await _http.send(
      'POST',
      _base.resolve('auth/login'),
      headers: _headers(),
      body: {'email': email, 'password': password},
    );
    return _authResult(response.object);
  }

  /// Exchanges a refresh token (native) or the refresh cookie (web) for a
  /// new pair of tokens. The old refresh token stops working.
  Future<AuthResult> refresh({String? refreshToken}) async {
    final response = await _http.send(
      'POST',
      _base.resolve('auth/refresh'),
      headers: _headers(),
      body: {'refreshToken': ?refreshToken},
    );
    return _authResult(response.object);
  }

  Future<void> signOut(String accessToken, {bool everywhere = false}) async {
    await _http.send(
      'POST',
      _base.resolve(everywhere ? 'auth/logout-all' : 'auth/logout'),
      headers: _headers(accessToken),
    );
  }

  Future<Account> account(String accessToken) async {
    final response = await _http.send(
      'GET',
      _base.resolve('account'),
      headers: _headers(accessToken),
    );
    return Account.fromJson(response.object);
  }

  Future<PasskeyCeremony> passkeyRegistrationOptions(String accessToken) async {
    final response = await _http.send(
      'POST',
      _base.resolve('passkeys/registration/options'),
      headers: _headers(accessToken),
      body: const <String, Object>{},
    );
    return _ceremony(response.object);
  }

  Future<PasskeyInfo> passkeyRegistrationVerify(
    String accessToken, {
    required String ceremonyId,
    required String name,
    required Map<String, dynamic> credential,
  }) async {
    final response = await _http.send(
      'POST',
      _base.resolve('passkeys/registration/verify'),
      headers: _headers(accessToken),
      body: {'ceremonyId': ceremonyId, 'name': name, 'credential': credential},
    );
    return PasskeyInfo.fromJson(response.object['passkey']);
  }

  Future<void> deletePasskey(String accessToken, String passkeyId) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(passkeyId)) {
      throw ArgumentError.value(passkeyId, 'passkeyId');
    }
    await _http.send(
      'DELETE',
      _base.resolve('passkeys/$passkeyId'),
      headers: _headers(accessToken),
    );
  }

  Future<PasskeyCeremony> passkeySignInOptions() async {
    final response = await _http.send(
      'POST',
      _base.resolve('auth/passkey/options'),
      headers: _headers(),
      body: const <String, Object>{},
    );
    return _ceremony(response.object);
  }

  Future<AuthResult> passkeySignInVerify({
    required String ceremonyId,
    required Map<String, dynamic> credential,
  }) async {
    final response = await _http.send(
      'POST',
      _base.resolve('auth/passkey/verify'),
      headers: _headers(),
      body: {'ceremonyId': ceremonyId, 'credential': credential},
    );
    return _authResult(response.object);
  }

  AuthResult _authResult(Map<String, dynamic> json) {
    final session = json['session'];
    if (session is! Map<String, dynamic>) throw const BadResponseException();
    final access = session['accessToken'];
    final expiresIn = session['accessTokenExpiresIn'];
    final refresh = session['refreshToken'];
    if (access is! String || access.isEmpty || expiresIn is! int) {
      throw const BadResponseException();
    }
    return (
      user: User.fromJson(json['user']),
      tokens: SessionTokens(
        accessToken: access,
        accessExpiresAt: _now().add(Duration(seconds: expiresIn)),
        refreshToken: refresh is String && refresh.isNotEmpty ? refresh : null,
      ),
    );
  }

  PasskeyCeremony _ceremony(Map<String, dynamic> json) {
    final id = json['ceremonyId'];
    final options = json['publicKey'];
    if (id is! String || options is! Map<String, dynamic>) {
      throw const BadResponseException();
    }
    return (ceremonyId: id, publicKey: options);
  }
}
