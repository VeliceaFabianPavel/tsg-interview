import 'dart:async';

import '../../../core/network/app_exception.dart';
import '../../../core/time/clock.dart';
import '../domain/account.dart';
import 'auth_api.dart';
import 'passkey_service.dart';
import 'refresh_token_store.dart';

/// Owns the session of the signed-in user.
///
/// * The access token is kept **in memory only** and renewed shortly before
///   it expires.
/// * The refresh token is kept in the OS keystore (native) or in an HttpOnly
///   cookie (web), and is rotated on every use: each refresh returns a new
///   one and invalidates the old. If a stolen token is ever replayed, the
///   server sees the reuse and ends the whole session.
/// * Concurrent requests share one refresh (no thundering herd that would
///   look like token reuse).
/// * When the session cannot be renewed, [onSessionEnded] fires and the
///   app returns to the sign-in screen.
class AuthRepository {
  AuthRepository({
    required this._api,
    required this._tokens,
    required this._passkeys,
    required this._clock,
  });

  final AuthApi _api;
  final RefreshTokenStore _tokens;
  final PasskeyService _passkeys;
  final Clock _clock;

  SessionTokens? _session;
  Future<AuthResult>? _refreshing;

  /// Called when the session ends without the user asking for it.
  void Function(String notice)? onSessionEnded;

  bool get hasSession => _session != null;

  /// Restores the previous session at launch.
  ///
  /// `user` is `null` when there is no session to restore. `ended` tells
  /// that there was one, but the server no longer accepts it (it expired,
  /// or was ended from another device).
  Future<({User? user, bool ended})> restore() async {
    if (!await _tokens.mayHaveSession()) return (user: null, ended: false);
    final stored = await _tokens.read();
    try {
      final result = await _refresh(stored);
      return (user: result.user, ended: false);
    } on HttpStatusException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 400) {
        await _forget();
        return (user: null, ended: true);
      }
      rethrow;
    }
  }

  Future<User> signIn({required String email, required String password}) async =>
      _adopt(await _api.signIn(email: email.trim(), password: password));

  Future<User> register({
    required String email,
    required String password,
    required String displayName,
  }) async => _adopt(
    await _api.register(email: email.trim(), password: password, displayName: displayName.trim()),
  );

  /// Usernameless sign-in: the authenticator offers the passkeys it holds
  /// for this site and the server finds the account from the one chosen.
  Future<User> signInWithPasskey() async {
    final ceremony = await _api.passkeySignInOptions();
    final credential = await _passkeys.authenticate(ceremony.publicKey);
    return _adopt(
      await _api.passkeySignInVerify(ceremonyId: ceremony.ceremonyId, credential: credential),
    );
  }

  Future<Account> account() => _authorized(_api.account);

  Future<PasskeyInfo> addPasskey({required String name}) async {
    final ceremony = await _authorized(_api.passkeyRegistrationOptions);
    final credential = await _passkeys.create(ceremony.publicKey);
    return _authorized(
      (token) => _api.passkeyRegistrationVerify(
        token,
        ceremonyId: ceremony.ceremonyId,
        name: name,
        credential: credential,
      ),
    );
  }

  Future<void> deletePasskey(String id) => _authorized((t) => _api.deletePasskey(t, id));

  /// Ends this session, or every session of the account. Local state is
  /// cleared even when the server cannot be reached.
  Future<void> signOut({bool everywhere = false}) async {
    try {
      final token = await _validAccessToken();
      await _api.signOut(token, everywhere: everywhere);
    } on AppException {
      // Signing out must always succeed locally.
    } finally {
      await _forget();
    }
  }

  Future<User> _adopt(AuthResult result) async {
    // Native: the new refresh token. Web: the token is in the cookie the
    // response just set; the store only notes that a session exists.
    final refresh = result.tokens.refreshToken;
    if (refresh != null || _api.isWeb) await _tokens.write(refresh ?? '');
    _session = result.tokens;
    return result.user;
  }

  Future<void> _forget() async {
    _session = null;
    await _tokens.clear();
  }

  Future<AuthResult> _refresh(String? token) {
    return _refreshing ??= () async {
      try {
        AuthResult result;
        try {
          result = await _api.refresh(refreshToken: token);
        } on HttpStatusException catch (e) {
          // Web only: another tab rotated the shared refresh cookie a moment
          // ago. The browser already holds the new cookie, so one more try
          // succeeds.
          if (e.code != 'refresh_superseded') rethrow;
          result = await _api.refresh(refreshToken: token);
        }
        await _adopt(result);
        return result;
      } finally {
        _refreshing = null;
      }
    }();
  }

  Future<String> _validAccessToken() async {
    final session = _session;
    if (session == null) {
      throw const HttpStatusException(401, 'Please sign in.');
    }
    final renewAt = session.accessExpiresAt.subtract(const Duration(seconds: 30));
    if (_clock.now().isBefore(renewAt)) return session.accessToken;
    final result = await _refresh(await _tokens.read());
    return result.tokens.accessToken;
  }

  /// Runs an authenticated call. On a 401 the tokens are renewed once and
  /// the call repeated; if that fails as well the session has ended.
  Future<T> _authorized<T>(Future<T> Function(String accessToken) call) async {
    try {
      return await call(await _validAccessToken());
    } on HttpStatusException catch (e) {
      if (!e.isUnauthorized) rethrow;
    }
    try {
      final result = await _refresh(await _tokens.read());
      return await call(result.tokens.accessToken);
    } on HttpStatusException catch (e) {
      if (e.isUnauthorized) {
        await _forget();
        onSessionEnded?.call('Your session has ended. Please sign in again.');
      }
      rethrow;
    }
  }
}
