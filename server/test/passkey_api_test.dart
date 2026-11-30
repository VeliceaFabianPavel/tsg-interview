import 'package:test/test.dart';

import 'support/harness.dart';
import 'support/soft_authenticator.dart';

/// Passkeys end to end: the server's real API, a software authenticator
/// standing in for Face ID / Windows Hello.
void main() {
  late Harness h;
  late SoftAuthenticator device;
  late Session session;

  setUp(() async {
    h = Harness();
    device = SoftAuthenticator(origin: Harness.origin);
    session = await h.register();
  });
  tearDown(() async {
    expect(h.unexpected, isEmpty);
    await h.close();
  });

  Future<Map<String, dynamic>> registrationOptions([String? token]) async {
    final r = await h.call(
      'POST',
      '/api/v1/passkeys/registration/options',
      token: token ?? session.accessToken,
      body: const <String, Object>{},
    );
    expect(r.status, 200, reason: r.text);
    return r.object;
  }

  Future<TestResponse> addPasskey({
    String name = 'Laptop',
    Map<String, Object?>? credential,
    String? ceremonyId,
  }) async {
    final options = await registrationOptions();
    return h.call(
      'POST',
      '/api/v1/passkeys/registration/verify',
      token: session.accessToken,
      body: {
        'ceremonyId': ceremonyId ?? options['ceremonyId'],
        'name': name,
        'credential': credential ?? device.create(options['publicKey'] as Map<String, dynamic>),
      },
    );
  }

  Future<Map<String, dynamic>> signInOptions() async {
    final r = await h.call('POST', '/api/v1/auth/passkey/options', body: const <String, Object>{});
    expect(r.status, 200);
    return r.object;
  }

  Future<TestResponse> signIn(Map<String, dynamic> options, Map<String, Object?> credential) =>
      h.call(
        'POST',
        '/api/v1/auth/passkey/verify',
        body: {'ceremonyId': options['ceremonyId'], 'credential': credential},
      );

  group('registration options', () {
    test('ask for a discoverable, user-verified passkey and no attestation', () async {
      final options = await registrationOptions();
      final pk = options['publicKey'] as Map<String, dynamic>;
      expect(pk['rp'], {'id': 'localhost', 'name': 'Dispatch'});
      expect(pk['attestation'], 'none');
      expect(pk['authenticatorSelection'], {
        'residentKey': 'required',
        'requireResidentKey': true,
        'userVerification': 'required',
      });
      expect((pk['pubKeyCredParams'] as List).map((p) => (p as Map)['alg']).toList(), [-7, -257]);
      expect(pk['challenge'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')), reason: '32 random bytes');
      final user = pk['user'] as Map<String, dynamic>;
      expect(
        user['id'],
        isNot(contains(session.userId)),
        reason: 'the user handle is random, not the account id',
      );
      expect(user['name'], 'ana@example.com');
    });

    test('need a signed-in user', () async {
      final r = await h.call(
        'POST',
        '/api/v1/passkeys/registration/options',
        body: const <String, Object>{},
      );
      expect(r.status, 401);
    });

    test('exclude passkeys the account already has', () async {
      await addPasskey();
      final pk = (await registrationOptions())['publicKey'] as Map<String, dynamic>;
      expect(pk['excludeCredentials'], hasLength(1));
    });
  });

  group('adding a passkey', () {
    test('stores it and lists it on the account', () async {
      final r = await addPasskey(name: 'Pixel 9');
      expect(r.status, 201, reason: r.text);
      final passkey = r.object['passkey'] as Map<String, dynamic>;
      expect(passkey['name'], 'Pixel 9');
      expect(passkey['syncable'], isTrue);
      expect(passkey['lastUsedAt'], isNull);

      final account = await h.call('GET', '/api/v1/account', token: session.accessToken);
      expect(account.object['passkeys'], [passkey]);
    });

    test('a challenge can be answered once only', () async {
      final options = await registrationOptions();
      final credential = device.create(options['publicKey'] as Map<String, dynamic>);
      final first = await addPasskey(
        ceremonyId: options['ceremonyId'] as String,
        credential: credential,
      );
      expect(first.status, 201);
      final again = await addPasskey(
        ceremonyId: options['ceremonyId'] as String,
        credential: credential,
      );
      expect(again.status, 400);
      expect(again.errorCode, 'ceremony_expired');
    });

    test('a challenge expires after five minutes', () async {
      final options = await registrationOptions();
      h.advance(const Duration(minutes: 5, seconds: 1));
      final r = await addPasskey(
        ceremonyId: options['ceremonyId'] as String,
        credential: device.create(options['publicKey'] as Map<String, dynamic>),
      );
      expect(r.errorCode, 'ceremony_expired');
    });

    test("another account's ceremony cannot be completed", () async {
      final mallory = await h.register(email: 'mallory@example.com');
      final options = await registrationOptions(mallory.accessToken);
      final r = await addPasskey(
        ceremonyId: options['ceremonyId'] as String,
        credential: device.create(options['publicKey'] as Map<String, dynamic>),
      );
      expect(r.status, 401);
      expect(r.errorCode, 'passkey_rejected');
    });

    final tampered =
        <String, Map<String, Object?> Function(Map<String, dynamic> options, SoftAuthenticator d)>{
          'without user verification': (o, d) => d.create(o, userVerified: false),
          'for another website': (o, d) => d.create(o, overrideRpId: 'evil.example'),
          'for another challenge': (o, d) => d.create(o, overrideChallenge: 'A' * 43),
          'with a sign-in response type': (o, d) => d.create(o, type: 'webauthn.get'),
          'from a cross-origin frame': (o, d) => d.create(o, crossOrigin: true),
          'from another origin': (o, d) => (d..origin = 'https://evil.example').create(o),
        };
    for (final MapEntry(key: what, value: build) in tampered.entries) {
      test('refuses a passkey created $what', () async {
        final options = await registrationOptions();
        final r = await addPasskey(
          ceremonyId: options['ceremonyId'] as String,
          credential: build(options['publicKey'] as Map<String, dynamic>, device),
        );
        expect(r.status, 401, reason: r.text);
        expect(r.errorCode, 'passkey_rejected');
      });
    }

    test('refuses a name with markup', () async {
      final r = await addPasskey(name: '<img src=x>');
      expect(r.status, 400);
    });
  });

  group('signing in with a passkey', () {
    setUp(() async => expect((await addPasskey()).status, 201));

    test('needs no email and returns a session', () async {
      final options = await signInOptions();
      final pk = options['publicKey'] as Map<String, dynamic>;
      expect(pk['allowCredentials'], isEmpty, reason: 'nothing reveals which accounts exist');
      expect(pk['userVerification'], 'required');

      final r = await signIn(options, device.get(pk));
      expect(r.status, 200, reason: r.text);
      expect((r.object['user'] as Map)['id'], session.userId);
      final next = Session.from(r);
      expect((await h.call('GET', '/api/v1/account', token: next.accessToken)).status, 200);

      final account = await h.call('GET', '/api/v1/account', token: next.accessToken);
      final passkey = (account.object['passkeys'] as List).single as Map;
      expect(passkey['lastUsedAt'], isNotNull);
    });

    final tampered =
        <String, Map<String, Object?> Function(Map<String, dynamic> pk, SoftAuthenticator d)>{
          'a bad signature': (pk, d) => d.get(pk, corruptSignature: true),
          'no user verification': (pk, d) => d.get(pk, userVerified: false),
          'no user presence': (pk, d) => d.get(pk, userPresent: false),
          'another challenge': (pk, d) => d.get(pk, overrideChallenge: 'B' * 43),
          'a registration response type': (pk, d) => d.get(pk, type: 'webauthn.create'),
          "someone else's user handle": (pk, d) => d.get(pk, overrideUserHandle: 'C' * 43),
          'another origin': (pk, d) => (d..origin = 'https://evil.example').get(pk),
        };
    for (final MapEntry(key: what, value: build) in tampered.entries) {
      test('refuses an assertion with $what', () async {
        final options = await signInOptions();
        final r = await signIn(
          options,
          build(options['publicKey'] as Map<String, dynamic>, device),
        );
        expect(r.status, 401, reason: r.text);
        expect(r.errorCode, 'passkey_rejected');
        expect(r.object.containsKey('session'), isFalse);
      });
    }

    test('refuses a passkey the server does not know', () async {
      final stranger = SoftAuthenticator(origin: Harness.origin)
        ..create({
          'rp': {'id': 'localhost', 'name': 'Dispatch'},
          'user': {'id': 'AAAA', 'name': 'x', 'displayName': 'x'},
          'challenge': 'AAAA',
        });
      final options = await signInOptions();
      final r = await signIn(options, stranger.get(options['publicKey'] as Map<String, dynamic>));
      expect(r.errorCode, 'passkey_rejected');
    });

    test('an assertion cannot be replayed', () async {
      final options = await signInOptions();
      final credential = device.get(options['publicKey'] as Map<String, dynamic>);
      expect((await signIn(options, credential)).status, 200);
      final replay = await signIn(options, credential);
      expect(replay.errorCode, 'ceremony_expired');
    });

    test('a signature counter that goes backwards reveals a cloned key', () async {
      // An authenticator with a real counter: 5, then 6 ...
      var options = await signInOptions();
      final pk = options['publicKey'] as Map<String, dynamic>;
      expect((await signIn(options, device.get(pk, overrideSignCount: 5))).status, 200);
      options = await signInOptions();
      expect(
        (await signIn(
          options,
          device.get(options['publicKey'] as Map<String, dynamic>, overrideSignCount: 6),
        )).status,
        200,
      );
      // ... and a clone still at 4.
      options = await signInOptions();
      final clone = await signIn(
        options,
        device.get(options['publicKey'] as Map<String, dynamic>, overrideSignCount: 4),
      );
      expect(clone.errorCode, 'passkey_rejected');
    });
  });

  group('removing a passkey', () {
    test('deletes it, after which it no longer signs in', () async {
      final added = await addPasskey();
      final id = (added.object['passkey'] as Map)['id'] as String;
      final r = await h.call('DELETE', '/api/v1/passkeys/$id', token: session.accessToken);
      expect(r.status, 204);
      final options = await signInOptions();
      final signInAttempt = await signIn(
        options,
        device.get(options['publicKey'] as Map<String, dynamic>),
      );
      expect(signInAttempt.errorCode, 'passkey_rejected');
    });

    test("cannot touch another account's passkey", () async {
      final added = await addPasskey();
      final id = (added.object['passkey'] as Map)['id'] as String;
      final mallory = await h.register(email: 'mallory@example.com');
      final r = await h.call('DELETE', '/api/v1/passkeys/$id', token: mallory.accessToken);
      expect(r.status, 404);
      final account = await h.call('GET', '/api/v1/account', token: session.accessToken);
      expect(account.object['passkeys'], hasLength(1));
    });
  });
}
