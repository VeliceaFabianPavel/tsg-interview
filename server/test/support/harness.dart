import 'dart:convert';

import 'package:dispatch_server/dispatch_server.dart';
import 'package:dispatch_server/src/store/database.dart';
import 'package:shelf/shelf.dart';

/// Runs the whole server in memory: SQLite `:memory:`, a clock the test
/// moves by hand, a cheap Argon2 cost, and requests sent straight to the
/// shelf handler (no sockets).
class Harness {
  Harness({
    Map<String, String> env = const {},
    RateLimits Function(DateTime Function() now)? limits,
  }) {
    config = ServerConfig.fromEnvironment({
      'DISPATCH_DB': ':memory:',
      'DISPATCH_ORIGINS': origin,
      ...env,
    });
    server = DispatchServer.create(
      config,
      database: AppDatabase.open(':memory:'),
      now: () => now,
      hasher: PasswordHasher(cost: Argon2Cost.testing),
      limits:
          limits?.call(() => now) ??
          RateLimits(
            now: () => now,
            signInPerMinute: 1000,
            registrationsPerHour: 1000,
            apiPerMinute: 10000,
          ),
      log: (_) {},
      onUnexpected: (error, stack) => unexpected.add(error),
    );
  }

  static const origin = 'http://localhost:8787';

  late final ServerConfig config;
  late final DispatchServer server;
  DateTime now = DateTime.utc(2026, 12, 4, 10);
  final unexpected = <Object>[];

  void advance(Duration duration) => now = now.add(duration);

  Future<TestResponse> call(
    String method,
    String path, {
    Object? body,
    String? client = 'native',
    String? token,
    Map<String, String> headers = const {},
    String? rawBody,
  }) async {
    final request = Request(
      method,
      Uri.parse('http://localhost:8787$path'),
      body: rawBody ?? (body == null ? null : jsonEncode(body)),
      headers: {
        if (body != null || rawBody != null) 'content-type': 'application/json',
        'x-dispatch-client': ?client,
        if (token != null) 'authorization': 'Bearer $token',
        ...headers,
      },
    );
    final response = await server.handler(request);
    final text = await response.readAsString();
    Object? json;
    if (text.isNotEmpty && (response.headers['content-type'] ?? '').contains('json')) {
      json = jsonDecode(text);
    }
    return TestResponse(response.statusCode, json, response.headers, text);
  }

  /// Registers an account and returns its session.
  Future<Session> register({
    String email = 'ana@example.com',
    String password = 'river stone lamp 42',
    String name = 'Ana Popescu',
    String client = 'native',
  }) async {
    final r = await call(
      'POST',
      '/api/v1/auth/register',
      client: client,
      body: {'email': email, 'password': password, 'displayName': name},
    );
    if (r.status != 201) throw StateError('register failed: ${r.status} ${r.text}');
    return Session.from(r);
  }

  Future<void> close() => server.close();
}

class TestResponse {
  TestResponse(this.status, this.json, this.headers, this.text);

  final int status;
  final Object? json;
  final Map<String, String> headers;
  final String text;

  Map<String, dynamic> get object => json! as Map<String, dynamic>;

  String? get errorCode => (object['error'] as Map<String, dynamic>?)?['code'] as String?;

  /// The value of the `dispatch_rt` cookie this response sets, if any.
  String? get refreshCookie {
    final header = headers['set-cookie'];
    if (header == null) return null;
    final match = RegExp(r'dispatch_rt=([^;]*)').firstMatch(header);
    return match?.group(1);
  }
}

class Session {
  Session(this.userId, this.accessToken, this.refreshToken);

  factory Session.from(TestResponse r) {
    final session = r.object['session'] as Map<String, dynamic>;
    return Session(
      (r.object['user'] as Map<String, dynamic>)['id'] as String,
      session['accessToken'] as String,
      session['refreshToken'] as String? ?? r.refreshCookie,
    );
  }

  final String userId;
  final String accessToken;
  final String? refreshToken;
}
