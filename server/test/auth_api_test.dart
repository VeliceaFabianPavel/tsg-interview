import 'package:dispatch_server/dispatch_server.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() async {
    expect(h.unexpected, isEmpty, reason: 'no request should hit the generic 500 path');
    await h.close();
  });

  group('registration', () {
    test('creates an account and signs it in', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/register',
        body: {
          'email': '  Ana@Example.com ',
          'password': 'river stone lamp 42',
          'displayName': ' Ana  Popescu ',
        },
      );
      expect(r.status, 201);
      final user = r.object['user'] as Map<String, dynamic>;
      expect(user['email'], 'ana@example.com', reason: 'emails are trimmed and lower-cased');
      expect(user['displayName'], 'Ana Popescu', reason: 'inner whitespace is collapsed');
      expect(user['id'], matches(RegExp(r'^[A-Za-z0-9_-]{22}$')));
      expect(user.containsKey('passwordHash'), isFalse);
      final session = r.object['session'] as Map<String, dynamic>;
      expect(session['accessToken'], startsWith('dsp_at_'));
      expect(session['refreshToken'], startsWith('dsp_rt_'));
      expect(session['accessTokenExpiresIn'], 900);
    });

    test('refuses a second account with the same email', () async {
      await h.register();
      final r = await h.call(
        'POST',
        '/api/v1/auth/register',
        body: {
          'email': 'ANA@example.com',
          'password': 'another long password',
          'displayName': 'Someone',
        },
      );
      expect(r.status, 409);
      expect(r.errorCode, 'email_unavailable');
    });

    for (final (password, why) in [
      ('short pass', 'shorter than 12 characters'),
      ('aaaaaaaaaaaaaaaa', 'one repeated character'),
      ('password1234', 'a common password'),
      ('abcdefghijklmnop', 'a keyboard sequence'),
      ('ana.popescu-secret', 'contains the email name'),
      ('x' * 129, 'longer than 128 characters'),
    ]) {
      test('refuses a password that is $why', () async {
        final r = await h.call(
          'POST',
          '/api/v1/auth/register',
          body: {'email': 'ana.popescu@example.com', 'password': password, 'displayName': 'Ana'},
        );
        expect(r.status, 400);
        expect(r.errorCode, 'weak_password');
      });
    }

    test('refuses an invalid email or display name', () async {
      final badEmail = await h.call(
        'POST',
        '/api/v1/auth/register',
        body: {'email': 'not-an-email', 'password': 'river stone lamp 42', 'displayName': 'Ana'},
      );
      expect(badEmail.errorCode, 'invalid_email');
      final badName = await h.call(
        'POST',
        '/api/v1/auth/register',
        body: {
          'email': 'ana@example.com',
          'password': 'river stone lamp 42',
          'displayName': '<script>',
        },
      );
      expect(badName.errorCode, 'invalid_display_name');
    });

    test('accepts long passphrases with any characters', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/register',
        body: {
          'email': 'ion@example.com',
          'password': 'ceașcă de ceai 🍵 la munte',
          'displayName': 'Ion',
        },
      );
      expect(r.status, 201);
      final login = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ion@example.com', 'password': 'ceașcă de ceai 🍵 la munte'},
      );
      expect(login.status, 200);
    });
  });

  group('password sign-in', () {
    setUp(() => h.register());

    test('works with the right password', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ana@example.com', 'password': 'river stone lamp 42'},
      );
      expect(r.status, 200);
      expect((r.object['user'] as Map)['email'], 'ana@example.com');
    });

    test('gives the same answer for a wrong password and an unknown email', () async {
      final wrong = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ana@example.com', 'password': 'not the password'},
      );
      final unknown = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'nobody@example.com', 'password': 'not the password'},
      );
      expect(wrong.status, 401);
      expect(unknown.status, 401);
      expect(wrong.text, unknown.text);
    });

    test('locks an email address after repeated failures, then lets it try again', () async {
      Future<TestResponse> attempt(String password) => h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ana@example.com', 'password': password},
      );
      for (var i = 0; i < 6; i++) {
        expect((await attempt('wrong password $i')).status, 401);
      }
      final locked = await attempt('river stone lamp 42');
      expect(locked.status, 429, reason: 'even the right password waits out the lock');
      expect(locked.errorCode, 'rate_limited');
      expect(int.parse(locked.headers['retry-after']!), greaterThan(0));

      h.advance(const Duration(seconds: 31));
      expect((await attempt('river stone lamp 42')).status, 200);
    });

    test('locks unknown addresses the same way, so a lock reveals nothing', () async {
      for (var i = 0; i < 6; i++) {
        await h.call(
          'POST',
          '/api/v1/auth/login',
          body: {'email': 'ghost@example.com', 'password': 'guess $i'},
        );
      }
      final r = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ghost@example.com', 'password': 'x'},
      );
      expect(r.status, 429);
    });
  });

  group('per-IP rate limits', () {
    test('slow down sign-in bursts', () async {
      await h.close();
      h = Harness(limits: (now) => RateLimits(now: now, signInPerMinute: 3));
      for (var i = 0; i < 3; i++) {
        final r = await h.call(
          'POST',
          '/api/v1/auth/login',
          body: {'email': 'a$i@example.com', 'password': 'x'},
        );
        expect(r.status, 401);
      }
      final limited = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'b@example.com', 'password': 'x'},
      );
      expect(limited.status, 429);
      h.advance(const Duration(seconds: 20));
      final again = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'c@example.com', 'password': 'x'},
      );
      expect(again.status, 401);
    });
  });

  group('sessions', () {
    late Session session;
    setUp(() async => session = await h.register());

    test('the access token opens the account', () async {
      final r = await h.call('GET', '/api/v1/account', token: session.accessToken);
      expect(r.status, 200);
      expect((r.object['user'] as Map)['id'], session.userId);
      expect(r.object['passkeys'], isEmpty);
    });

    test('missing, malformed and unknown tokens are refused alike', () async {
      for (final token in [null, 'nonsense', 'dsp_at_${'A' * 43}', session.refreshToken]) {
        final r = await h.call('GET', '/api/v1/account', token: token);
        expect(r.status, 401, reason: 'token $token');
        expect(r.errorCode, 'unauthorized');
      }
    });

    test('the access token expires after 15 minutes', () async {
      h.advance(const Duration(minutes: 15));
      final r = await h.call('GET', '/api/v1/account', token: session.accessToken);
      expect(r.status, 401);
    });

    test('refresh rotates both tokens', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': session.refreshToken},
      );
      expect(r.status, 200);
      final next = Session.from(r);
      expect(next.accessToken, isNot(session.accessToken));
      expect(next.refreshToken, isNot(session.refreshToken));
      expect((await h.call('GET', '/api/v1/account', token: next.accessToken)).status, 200);
      expect(
        (await h.call('GET', '/api/v1/account', token: session.accessToken)).status,
        401,
        reason: 'the previous access token stops working',
      );
    });

    test('a reused refresh token ends the whole session', () async {
      final first = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': session.refreshToken},
      );
      final legit = Session.from(first);

      // Someone replays the old refresh token (stolen before rotation).
      final replay = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': session.refreshToken},
      );
      expect(replay.status, 401);
      expect(replay.errorCode, 'session_ended');

      // The legitimate holder is signed out too: both parties lose access.
      expect((await h.call('GET', '/api/v1/account', token: legit.accessToken)).status, 401);
      final r = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': legit.refreshToken},
      );
      expect(r.status, 401);
    });

    test('an unused session ends after 30 days, an active one after 90', () async {
      h.advance(const Duration(days: 30, seconds: 1));
      final idle = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': session.refreshToken},
      );
      expect(idle.status, 401);

      var active = await h.register(email: 'ion@example.com');
      // Used every 20 days: still alive at day 80 ...
      for (var day = 20; day <= 80; day += 20) {
        h.advance(const Duration(days: 20));
        final r = await h.call(
          'POST',
          '/api/v1/auth/refresh',
          body: {'refreshToken': active.refreshToken},
        );
        expect(r.status, 200, reason: 'day $day');
        active = Session.from(r);
      }
      h.advance(const Duration(days: 11));
      final r = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        body: {'refreshToken': active.refreshToken},
      );
      expect(r.status, 401, reason: 'past the 90-day cap');
    });

    test('a native refresh token cannot be used as a web cookie', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: const <String, Object>{},
        headers: {'cookie': 'dispatch_rt=${session.refreshToken}'},
      );
      expect(r.status, 401);
    });

    test('sign out ends this session only', () async {
      final other = Session.from(
        await h.call(
          'POST',
          '/api/v1/auth/login',
          body: {'email': 'ana@example.com', 'password': 'river stone lamp 42'},
        ),
      );
      final r = await h.call('POST', '/api/v1/auth/logout', token: session.accessToken);
      expect(r.status, 204);
      expect((await h.call('GET', '/api/v1/account', token: session.accessToken)).status, 401);
      expect(
        (await h.call(
          'POST',
          '/api/v1/auth/refresh',
          body: {'refreshToken': session.refreshToken},
        )).status,
        401,
      );
      expect((await h.call('GET', '/api/v1/account', token: other.accessToken)).status, 200);
    });

    test('sign out everywhere ends every session of the account', () async {
      final other = Session.from(
        await h.call(
          'POST',
          '/api/v1/auth/login',
          body: {'email': 'ana@example.com', 'password': 'river stone lamp 42'},
        ),
      );
      final stranger = await h.register(email: 'ion@example.com');
      expect(
        (await h.call('POST', '/api/v1/auth/logout-all', token: session.accessToken)).status,
        204,
      );
      expect((await h.call('GET', '/api/v1/account', token: session.accessToken)).status, 401);
      expect((await h.call('GET', '/api/v1/account', token: other.accessToken)).status, 401);
      expect((await h.call('GET', '/api/v1/account', token: stranger.accessToken)).status, 200);
    });
  });

  group('web sessions', () {
    test('the refresh token travels only as an HttpOnly, SameSite=Strict cookie', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/register',
        client: 'web',
        body: {'email': 'ana@example.com', 'password': 'river stone lamp 42', 'displayName': 'Ana'},
      );
      expect(r.status, 201);
      expect((r.object['session'] as Map).containsKey('refreshToken'), isFalse);
      final cookie = r.headers['set-cookie']!;
      expect(cookie, contains('HttpOnly'));
      expect(cookie, contains('Secure'));
      expect(cookie, contains('SameSite=Strict'));
      expect(cookie, contains('Path=/api/v1/auth'));
      expect(r.refreshCookie, startsWith('dsp_rt_'));
    });

    test('refresh reads the cookie and ignores a token in the body', () async {
      final session = await h.register(client: 'web');
      final viaBody = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: {'refreshToken': session.refreshToken},
      );
      expect(viaBody.status, 401);

      final viaCookie = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: const <String, Object>{},
        headers: {'cookie': 'theme=dark; dispatch_rt=${session.refreshToken}'},
      );
      expect(viaCookie.status, 200);
      expect(viaCookie.refreshCookie, isNot(session.refreshToken));
    });

    test('two tabs refreshing at once do not end the session', () async {
      final session = await h.register(client: 'web');
      Future<TestResponse> refresh(String token) => h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: const <String, Object>{},
        headers: {'cookie': 'dispatch_rt=$token'},
      );
      final tabA = await refresh(session.refreshToken!);
      expect(tabA.status, 200);
      final tabB = await refresh(session.refreshToken!);
      expect(tabB.errorCode, 'refresh_superseded');
      // Tab B retries with the cookie tab A received.
      expect((await refresh(tabA.refreshCookie!)).status, 200);
    });

    test('an old cookie replayed later is treated as theft', () async {
      final session = await h.register(client: 'web');
      final rotated = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: const <String, Object>{},
        headers: {'cookie': 'dispatch_rt=${session.refreshToken}'},
      );
      h.advance(const Duration(minutes: 2));
      final replay = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: const <String, Object>{},
        headers: {'cookie': 'dispatch_rt=${session.refreshToken}'},
      );
      expect(replay.errorCode, 'session_ended');
      expect(
        replay.headers['set-cookie'],
        contains('Max-Age=0'),
        reason: 'the dead cookie is cleared',
      );
      final legit = await h.call(
        'POST',
        '/api/v1/auth/refresh',
        client: 'web',
        body: const <String, Object>{},
        headers: {'cookie': 'dispatch_rt=${rotated.refreshCookie}'},
      );
      expect(legit.status, 401);
    });

    test('sign out clears the cookie', () async {
      final session = await h.register(client: 'web');
      final r = await h.call(
        'POST',
        '/api/v1/auth/logout',
        client: 'web',
        token: session.accessToken,
      );
      expect(r.headers['set-cookie'], contains('Max-Age=0'));
    });
  });

  group('request hygiene', () {
    test('API calls without the client header are refused', () async {
      final r = await h.call('GET', '/api/v1/account', client: null);
      expect(r.status, 400);
      expect(r.errorCode, 'client_header_missing');
      expect((await h.call('GET', '/api/v1/health', client: null)).status, 200);
    });

    test('only JSON bodies are accepted', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/login',
        rawBody: 'email=ana@example.com&password=x',
        headers: {'content-type': 'application/x-www-form-urlencoded'},
      );
      expect(r.status, 415);
    });

    test('bodies over 64 KB are refused', () async {
      final r = await h.call('POST', '/api/v1/auth/login', rawBody: '{"email":"${'a' * 70000}"}');
      expect(r.status, 413);
    });

    test('malformed JSON and non-object JSON are refused', () async {
      expect((await h.call('POST', '/api/v1/auth/login', rawBody: '{"email":')).status, 400);
      expect((await h.call('POST', '/api/v1/auth/login', rawBody: '["email"]')).status, 400);
    });

    test('unknown routes answer 404 in JSON', () async {
      final r = await h.call('GET', '/api/v1/admin');
      expect(r.status, 404);
      expect(r.errorCode, 'not_found');
      expect((await h.call('GET', '/api/v2/account')).status, 404);
    });
  });

  group('CORS', () {
    test('a foreign origin is refused before anything runs', () async {
      final r = await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ana@example.com', 'password': 'x'},
        headers: {'origin': 'https://evil.example'},
      );
      expect(r.status, 403);
      expect(r.headers.containsKey('access-control-allow-origin'), isFalse);
    });

    test('the app origin gets a credentialed preflight', () async {
      final r = await h.call(
        'OPTIONS',
        '/api/v1/auth/refresh',
        client: null,
        headers: {'origin': Harness.origin},
      );
      expect(r.status, 204);
      expect(r.headers['access-control-allow-origin'], Harness.origin);
      expect(r.headers['access-control-allow-credentials'], 'true');
      expect(r.headers['access-control-allow-headers'], contains('X-Dispatch-Client'));
    });
  });

  group('security headers', () {
    test('are on every response', () async {
      final r = await h.call('GET', '/api/v1/health');
      expect(r.headers['x-content-type-options'], 'nosniff');
      expect(r.headers['x-frame-options'], 'DENY');
      expect(r.headers['referrer-policy'], 'no-referrer');
      expect(r.headers['content-security-policy'], contains("default-src 'none'"));
      expect(r.headers['cache-control'], 'no-store');
      expect(r.headers['x-xss-protection'], '0');
      expect(r.headers.containsKey('x-powered-by'), isFalse);
    });
  });

  group('audit log', () {
    test('records security events without secrets', () async {
      final session = await h.register();
      await h.call(
        'POST',
        '/api/v1/auth/login',
        body: {'email': 'ana@example.com', 'password': 'wrong one'},
      );
      await h.call('POST', '/api/v1/auth/refresh', body: {'refreshToken': session.refreshToken});
      h.advance(const Duration(minutes: 1));
      await h.call('POST', '/api/v1/auth/refresh', body: {'refreshToken': session.refreshToken});
      final rows = h.server.database.db.select('SELECT event, detail FROM audit_log ORDER BY id');
      expect(rows.map((r) => r['event']).toList(), [
        'account_created',
        'sign_in_failed',
        'refresh_token_reuse',
      ]);
      for (final row in rows) {
        expect('${row['detail']}', isNot(contains('dsp_')));
        expect('${row['detail']}', isNot(contains('wrong one')));
      }
    });

    test('stores only hashes of tokens', () async {
      final session = await h.register();
      final rows = h.server.database.db.select('SELECT * FROM sessions');
      final dump = rows.map((r) => r.values.join('|')).join();
      expect(dump, isNot(contains(session.accessToken)));
      expect(dump, isNot(contains(session.refreshToken!)));
      final user = h.server.database.db.select('SELECT password_hash FROM users').first;
      expect(user['password_hash'], startsWith(r'$argon2id$v=19$'));
    });
  });
}
