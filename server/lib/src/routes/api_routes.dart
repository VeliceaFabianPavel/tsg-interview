import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/account_service.dart';
import '../auth/passkey_service.dart';
import '../auth/session_service.dart';
import '../http/api_error.dart';
import '../http/client_ip.dart';
import '../http/json.dart';
import '../http/rate_limiter.dart';
import '../store/records.dart';

/// Per-IP request budgets.
class RateLimits {
  RateLimits({
    required DateTime Function() now,
    int signInPerMinute = 20,
    int registrationsPerHour = 20,
    int apiPerMinute = 300,
  }) : signIn = RateLimiter.perPeriod(signInPerMinute, const Duration(minutes: 1), now: now),
       registration = RateLimiter.perPeriod(
         registrationsPerHour,
         const Duration(hours: 1),
         now: now,
       ),
       api = RateLimiter.perPeriod(apiPerMinute, const Duration(minutes: 1), now: now);

  /// Password and passkey sign-in, refresh.
  final RateLimiter signIn;
  final RateLimiter registration;

  /// Everything else under `/api/`.
  final RateLimiter api;
}

/// The JSON API under `/api/v1/`.
///
/// | Method | Path | Auth | Purpose |
/// |---|---|---|---|
/// | GET | `/health` | – | Liveness check. |
/// | POST | `/auth/register` | – | Create an account; signs in. |
/// | POST | `/auth/login` | – | Sign in with email and password. |
/// | POST | `/auth/refresh` | refresh token | New token pair (rotation). |
/// | POST | `/auth/logout` | access token | End this session. |
/// | POST | `/auth/logout-all` | access token | End every session of the account. |
/// | POST | `/auth/passkey/options` | – | Start a passkey sign-in. |
/// | POST | `/auth/passkey/verify` | – | Finish a passkey sign-in. |
/// | GET | `/account` | access token | Profile and passkeys. |
/// | POST | `/passkeys/registration/options` | access token | Start adding a passkey. |
/// | POST | `/passkeys/registration/verify` | access token | Finish adding a passkey. |
/// | DELETE | `/passkeys/<id>` | access token | Remove a passkey. |
class ApiRoutes {
  ApiRoutes({
    required this.accounts,
    required this.passkeys,
    required this.sessions,
    required this.limits,
    required this.trustProxy,
    required this._now,
  });

  final AccountService accounts;
  final PasskeyService passkeys;
  final SessionService sessions;
  final RateLimits limits;
  final bool trustProxy;
  final DateTime Function() _now;

  /// Name of the web refresh cookie. Scoped to the auth endpoints, so it
  /// never travels with any other request.
  static const refreshCookie = 'dispatch_rt';
  static const _cookiePath = '/api/v1/auth';

  Handler get handler {
    final router = Router(notFoundHandler: (_) => throw const ApiError.notFound())
      ..get('/health', (Request _) => jsonResponse({'status': 'ok'}))
      ..post('/auth/register', _register)
      ..post('/auth/login', _login)
      ..post('/auth/refresh', _refresh)
      ..post('/auth/logout', _logout)
      ..post('/auth/logout-all', _logoutAll)
      ..post('/auth/passkey/options', _passkeySignInOptions)
      ..post('/auth/passkey/verify', _passkeySignInVerify)
      ..get('/account', _account)
      ..post('/passkeys/registration/options', _passkeyRegistrationOptions)
      ..post('/passkeys/registration/verify', _passkeyRegistrationVerify)
      ..delete('/passkeys/<id>', _deletePasskey);
    return const Pipeline().addMiddleware(_limit(limits.api)).addHandler(router.call);
  }

  // ------------------------------------------------------------- sessions

  Future<Response> _register(Request request) async {
    _spend(limits.registration, request);
    final body = await readJsonObject(request);
    final ip = _ip(request);
    final user = await accounts.register(
      email: body['email'],
      password: body['password'],
      displayName: body['displayName'],
      ip: ip,
    );
    return _signedIn(request, user, 'password', status: 201);
  }

  Future<Response> _login(Request request) async {
    _spend(limits.signIn, request);
    final body = await readJsonObject(request);
    final user = await accounts.signIn(
      email: body['email'],
      password: body['password'],
      ip: _ip(request),
    );
    return _signedIn(request, user, 'password');
  }

  Future<Response> _refresh(Request request) async {
    _spend(limits.signIn, request);
    final client = _client(request);
    final body = await readJsonObject(request);
    // Each kind of client has exactly one way to present the token.
    final token = switch (client) {
      ClientKind.web => _cookie(request, refreshCookie),
      ClientKind.native => body['refreshToken'] is String ? body['refreshToken'] as String : null,
    };
    try {
      final result = sessions.refresh(token, client: client, ip: _ip(request));
      return _sessionResponse(client, result.user, result.issued);
    } on ApiError catch (e) {
      if (e.code != 'session_ended' || client != ClientKind.web) rethrow;
      // Drop the dead cookie along with the error.
      return jsonResponse(e.toJson(), status: e.status, headers: {'set-cookie': _clearCookie()});
    }
  }

  Response _logout(Request request) {
    final auth = sessions.authenticate(request.headers['authorization']);
    sessions.revoke(auth.session.id);
    return Response(
      204,
      headers: {'cache-control': 'no-store', 'set-cookie': ?_clearCookieFor(request)},
    );
  }

  Response _logoutAll(Request request) {
    final auth = sessions.authenticate(request.headers['authorization']);
    sessions.revokeAll(auth.user.id);
    return Response(
      204,
      headers: {'cache-control': 'no-store', 'set-cookie': ?_clearCookieFor(request)},
    );
  }

  // --------------------------------------------------------------- account

  Response _account(Request request) {
    final auth = sessions.authenticate(request.headers['authorization']);
    return jsonResponse({
      'user': auth.user.toPublicJson(),
      'passkeys': [for (final p in passkeys.list(auth.user)) p.toPublicJson()],
    });
  }

  // -------------------------------------------------------------- passkeys

  Future<Response> _passkeyRegistrationOptions(Request request) async {
    final auth = sessions.authenticate(request.headers['authorization']);
    await readJsonObject(request);
    final options = passkeys.registrationOptions(auth.user);
    return jsonResponse({'ceremonyId': options.ceremonyId, 'publicKey': options.publicKey});
  }

  Future<Response> _passkeyRegistrationVerify(Request request) async {
    final auth = sessions.authenticate(request.headers['authorization']);
    final body = await readJsonObject(request);
    final record = passkeys.completeRegistration(
      auth.user,
      ceremonyId: body['ceremonyId'],
      credential: body['credential'],
      name: body['name'],
      ip: _ip(request),
    );
    return jsonResponse({'passkey': record.toPublicJson()}, status: 201);
  }

  Response _deletePasskey(Request request, String id) {
    final auth = sessions.authenticate(request.headers['authorization']);
    passkeys.delete(auth.user, id, ip: _ip(request));
    return Response(204, headers: {'cache-control': 'no-store'});
  }

  Future<Response> _passkeySignInOptions(Request request) async {
    _spend(limits.signIn, request);
    await readJsonObject(request);
    final options = passkeys.signInOptions();
    return jsonResponse({'ceremonyId': options.ceremonyId, 'publicKey': options.publicKey});
  }

  Future<Response> _passkeySignInVerify(Request request) async {
    _spend(limits.signIn, request);
    final body = await readJsonObject(request);
    final user = passkeys.completeSignIn(
      ceremonyId: body['ceremonyId'],
      credential: body['credential'],
      ip: _ip(request),
    );
    return _signedIn(request, user, 'passkey');
  }

  // --------------------------------------------------------------- helpers

  Response _signedIn(Request request, UserRecord user, String method, {int status = 200}) {
    final client = _client(request);
    final issued = sessions.issue(userId: user.id, client: client, authMethod: method);
    return _sessionResponse(client, user, issued, status: status);
  }

  /// The session response. A native client receives the refresh token in
  /// the body; a browser receives it only as an HttpOnly cookie.
  Response _sessionResponse(
    ClientKind client,
    UserRecord user,
    IssuedSession issued, {
    int status = 200,
  }) {
    return jsonResponse(
      {
        'user': user.toPublicJson(),
        'session': {
          'accessToken': issued.accessToken,
          'accessTokenExpiresIn': issued.accessExpiresIn.inSeconds,
          if (client == ClientKind.native) 'refreshToken': issued.refreshToken,
        },
      },
      status: status,
      headers: {if (client == ClientKind.web) 'set-cookie': _setCookie(issued)},
    );
  }

  /// Always `Secure`: browsers accept Secure cookies from
  /// `http://localhost`, and every other origin must be HTTPS (the config
  /// refuses anything else).
  String _setCookie(IssuedSession issued) {
    final maxAge = issued.refreshExpiresAt.difference(_now()).inSeconds.clamp(0, 1 << 31);
    return '$refreshCookie=${issued.refreshToken}; Path=$_cookiePath; Max-Age=$maxAge; HttpOnly; Secure; SameSite=Strict';
  }

  static String _clearCookie() =>
      '$refreshCookie=; Path=$_cookiePath; Max-Age=0; HttpOnly; Secure; SameSite=Strict';

  static String? _clearCookieFor(Request request) =>
      _client(request) == ClientKind.web ? _clearCookie() : null;

  static ClientKind _client(Request request) =>
      ClientKind.parse(request.headers['x-dispatch-client']);

  static String? _cookie(Request request, String name) {
    final header = request.headers['cookie'];
    if (header == null) return null;
    for (final part in header.split(';')) {
      final index = part.indexOf('=');
      if (index > 0 && part.substring(0, index).trim() == name) {
        return part.substring(index + 1).trim();
      }
    }
    return null;
  }

  String _ip(Request request) => clientIp(request, trustProxy: trustProxy);

  void _spend(RateLimiter limiter, Request request) {
    final wait = limiter.take(_ip(request));
    if (wait != null) throw ApiError.tooManyRequests(wait);
  }

  Middleware _limit(RateLimiter limiter) =>
      (inner) => (request) {
        _spend(limiter, request);
        return inner(request);
      };
}
