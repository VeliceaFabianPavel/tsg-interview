import 'dart:convert';

import 'package:dispatch/core/network/app_exception.dart';
import 'package:dispatch/core/network/json_http_client.dart';
import 'package:dispatch/core/time/clock.dart';
import 'package:dispatch/features/auth/data/auth_api.dart';
import 'package:dispatch/features/auth/data/auth_repository.dart';
import 'package:dispatch/features/auth/data/passkey_service.dart';
import 'package:dispatch/features/auth/data/refresh_token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';

class _NoPasskeys extends Mock implements PasskeyService {}

class _Clock implements Clock {
  DateTime instant = DateTime.utc(2026, 12, 4, 10);
  @override
  DateTime now() => instant;
}

/// A small stand-in for the Dispatch server: it issues numbered tokens,
/// rotates refresh tokens and can be told to fail in specific ways.
class _FakeServer {
  var _serial = 0;
  final validRefresh = <String>{};
  final validAccess = <String>{};
  final calls = <String>[];

  /// Error code to answer the next refresh with (web tab race, ended session).
  String? nextRefreshError;
  bool offline = false;

  late final client = MockClient((request) async {
    if (offline) throw http.ClientException('offline');
    final path = request.url.path.replaceFirst('/api/v1/', '');
    calls.add(path);
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    switch (path) {
      case 'auth/register' || 'auth/login':
        return _session();
      case 'auth/refresh':
        await Future<void>.delayed(const Duration(milliseconds: 5));
        final error = nextRefreshError;
        if (error != null) {
          nextRefreshError = null;
          return _error(401, error);
        }
        if (!validRefresh.remove(body['refreshToken'])) return _error(401, 'session_ended');
        return _session();
      case 'account':
        final token = request.headers['authorization']?.replaceFirst('Bearer ', '');
        if (!validAccess.contains(token)) return _error(401, 'unauthorized');
        return _json(200, {'user': _user, 'passkeys': <Object>[]});
      case 'auth/logout':
        return http.Response('', 204);
    }
    return _error(404, 'not_found');
  });

  static const _user = {
    'id': 'user_0123456789',
    'email': 'ana@example.com',
    'displayName': 'Ana',
    'createdAt': '2026-12-04T09:00:00.000Z',
  };

  http.Response _session() {
    _serial++;
    final access = 'access-$_serial';
    final refresh = 'refresh-$_serial';
    validAccess.add(access);
    validRefresh.add(refresh);
    return _json(200, {
      'user': _user,
      'session': {'accessToken': access, 'accessTokenExpiresIn': 900, 'refreshToken': refresh},
    });
  }

  http.Response _error(int status, String code) => _json(status, {
    'error': {'code': code, 'message': code},
  });

  http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

void main() {
  late _FakeServer server;
  late MemoryRefreshTokenStore tokens;
  late _Clock clock;
  late AuthRepository repo;

  setUp(() {
    server = _FakeServer();
    tokens = MemoryRefreshTokenStore();
    clock = _Clock();
    repo = AuthRepository(
      api: AuthApi(
        JsonHttpClient(server.client),
        baseUrl: Uri.parse('http://localhost:8787/api/v1/'),
        isWeb: false,
        now: clock.now,
      ),
      tokens: tokens,
      passkeys: _NoPasskeys(),
      clock: clock,
    );
  });

  test('registering keeps the refresh token in the store', () async {
    final user = await repo.register(
      email: ' ana@example.com ',
      password: 'river stone lamp 42',
      displayName: 'Ana',
    );
    expect(user.email, 'ana@example.com');
    expect(tokens.token, 'refresh-1');
    expect(repo.hasSession, isTrue);
  });

  test('restore does nothing when there was no session', () async {
    final restored = await repo.restore();
    expect(restored.user, isNull);
    expect(restored.ended, isFalse);
    expect(server.calls, isEmpty);
  });

  test('restore rotates the refresh token', () async {
    await repo.signIn(email: 'ana@example.com', password: 'pw');
    final fresh = AuthRepository(
      api: AuthApi(
        JsonHttpClient(server.client),
        baseUrl: Uri.parse('http://localhost:8787/api/v1/'),
        isWeb: false,
        now: clock.now,
      ),
      tokens: tokens,
      passkeys: _NoPasskeys(),
      clock: clock,
    );
    final restored = await fresh.restore();
    expect(restored.user?.displayName, 'Ana');
    expect(tokens.token, 'refresh-2');
    expect(server.validRefresh, {'refresh-2'}, reason: 'the old token no longer works');
  });

  test('restore reports a session ended elsewhere and forgets it', () async {
    tokens.token = 'revoked';
    final restored = await repo.restore();
    expect(restored.user, isNull);
    expect(restored.ended, isTrue);
    expect(tokens.token, isNull);
  });

  test('restore keeps the session when the server cannot be reached', () async {
    tokens.token = 'refresh-x';
    server.offline = true;
    await expectLater(repo.restore(), throwsA(isA<NetworkException>()));
    expect(tokens.token, 'refresh-x');
  });

  test('parallel calls with an expired access token share one refresh', () async {
    await repo.signIn(email: 'ana@example.com', password: 'pw');
    clock.instant = clock.instant.add(const Duration(minutes: 16));
    server.validAccess.clear();
    await Future.wait([repo.account(), repo.account(), repo.account()]);
    expect(server.calls.where((c) => c == 'auth/refresh'), hasLength(1));
  });

  test('a rejected access token is renewed once and the call repeated', () async {
    await repo.signIn(email: 'ana@example.com', password: 'pw');
    server.validAccess.clear(); // e.g. the server restarted its session table
    final account = await repo.account();
    expect(account.user.email, 'ana@example.com');
    expect(server.calls, ['auth/login', 'account', 'auth/refresh', 'account']);
  });

  test('when renewal fails too, the session ends and the app is told', () async {
    final notices = <String>[];
    repo.onSessionEnded = notices.add;
    await repo.signIn(email: 'ana@example.com', password: 'pw');
    server.validAccess.clear();
    server.validRefresh.clear();
    await expectLater(repo.account(), throwsA(isA<HttpStatusException>()));
    expect(notices, ['Your session has ended. Please sign in again.']);
    expect(tokens.token, isNull);
    expect(repo.hasSession, isFalse);
  });

  test('a refresh superseded by another tab is retried once', () async {
    await repo.signIn(email: 'ana@example.com', password: 'pw');
    server.validAccess.clear();
    server.nextRefreshError = 'refresh_superseded';
    await repo.account();
    expect(server.calls.where((c) => c == 'auth/refresh'), hasLength(2));
  });

  test('signing out always clears local state, even offline', () async {
    await repo.signIn(email: 'ana@example.com', password: 'pw');
    server.offline = true;
    await repo.signOut();
    expect(tokens.token, isNull);
    expect(repo.hasSession, isFalse);
  });
}
