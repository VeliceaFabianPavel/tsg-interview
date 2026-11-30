/// The Dispatch account server.
///
/// It does three things:
///
/// 1. **Accounts**: registration and sign-in with email and password
///    (Argon2id), or with a passkey (WebAuthn).
/// 2. **Sessions**: short-lived access tokens and rotating refresh tokens,
///    with reuse detection.
/// 3. **Hosting**: it can serve the Flutter web build, with a strict
///    Content-Security-Policy, so app and API share one origin.
///
/// News itself never passes through this server: the app reads it straight
/// from the public Hacker News API.
library;

import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'src/auth/account_service.dart';
import 'src/auth/login_throttle.dart';
import 'src/auth/passkey_service.dart';
import 'src/auth/session_service.dart';
import 'src/config.dart';
import 'src/crypto/password_hasher.dart';
import 'src/http/api_error.dart';
import 'src/http/middleware.dart';
import 'src/routes/api_routes.dart';
import 'src/routes/web_routes.dart';
import 'src/store/database.dart';
import 'src/webauthn/webauthn_verifier.dart';

export 'src/config.dart' show ConfigException, ServerConfig;
export 'src/crypto/password_hasher.dart' show Argon2Cost, PasswordHasher;
export 'src/routes/api_routes.dart' show RateLimits;

class DispatchServer {
  DispatchServer._(
    this.config,
    this.database,
    this.handler,
    this._accounts,
    this._sessions,
    this._passkeys,
  );

  /// Wires the server together. Every dependency with side effects can be
  /// replaced, which is how the tests run it in memory with a fake clock.
  static DispatchServer create(
    ServerConfig config, {
    AppDatabase? database,
    DateTime Function()? now,
    PasswordHasher? hasher,
    RateLimits? limits,
    void Function(String line)? log,
    void Function(Object error, StackTrace stack)? onUnexpected,
  }) {
    final clock = now ?? () => DateTime.now().toUtc();
    final db = database ?? AppDatabase.open(config.databasePath);
    final accounts = AccountService(
      db,
      hasher: hasher ?? PasswordHasher(),
      throttle: LoginThrottle(now: clock),
      now: clock,
    );
    final sessions = SessionService(db, now: clock);
    final passkeys = PasskeyService(
      db,
      verifier: WebAuthnVerifier(config.relyingParty),
      now: clock,
    );
    final api = ApiRoutes(
      accounts: accounts,
      passkeys: passkeys,
      sessions: sessions,
      limits:
          limits ??
          RateLimits(
            now: clock,
            signInPerMinute: config.signInPerMinute,
            registrationsPerHour: config.registrationsPerHour,
          ),
      trustProxy: config.trustProxy,
      now: clock,
    );

    final root = config.webRoot;
    final router = Router()
      ..mount('/api/v1/', api.handler)
      ..mount('/api/', (_) => errorResponse(const ApiError.notFound()))
      ..mount('/.well-known/', wellKnownHandler(config))
      ..mount('/', root == null ? noWebBuild : webAppHandler(root));

    final handler = const Pipeline()
        .addMiddleware(accessLog(write: log))
        .addMiddleware(
          securityHeaders(
            contentSecurityPolicy: webContentSecurityPolicy(newsApiOrigin: config.newsApiOrigin),
          ),
        )
        .addMiddleware(handleErrors(onUnexpected: onUnexpected))
        .addMiddleware(cors(allowedOrigins: config.allowedWebOrigins))
        .addMiddleware(requireClientHeader())
        .addHandler(router.call);

    return DispatchServer._(config, db, handler, accounts, sessions, passkeys);
  }

  final ServerConfig config;
  final AppDatabase database;

  /// The whole server as one shelf handler.
  final Handler handler;

  final AccountService _accounts;
  final SessionService _sessions;
  final PasskeyService _passkeys;

  HttpServer? _server;
  Timer? _housekeeping;

  /// Listens on the configured host and port.
  Future<HttpServer> serve() async {
    await _accounts.warmUp();
    final server = await shelf_io.serve(handler, config.host, config.port, poweredByHeader: null);
    // Limits that keep slow or idle clients from holding connections open.
    server
      ..idleTimeout = const Duration(seconds: 30)
      ..autoCompress = true;
    _server = server;
    _housekeeping = Timer.periodic(const Duration(minutes: 10), (_) => housekeeping());
    return server;
  }

  /// Deletes expired ceremonies and long-dead sessions.
  void housekeeping() {
    _passkeys.purgeExpired();
    _sessions.purge();
  }

  Future<void> close() async {
    _housekeeping?.cancel();
    await _server?.close();
    database.close();
  }
}
