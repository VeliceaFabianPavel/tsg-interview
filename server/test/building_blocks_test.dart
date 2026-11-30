import 'dart:typed_data';

import 'package:dispatch_server/dispatch_server.dart';
import 'package:dispatch_server/src/auth/login_throttle.dart';
import 'package:dispatch_server/src/crypto/bytes.dart';
import 'package:dispatch_server/src/crypto/tokens.dart';
import 'package:dispatch_server/src/http/rate_limiter.dart';
import 'package:dispatch_server/src/webauthn/authenticator_data.dart';
import 'package:dispatch_server/src/webauthn/cbor.dart';
import 'package:dispatch_server/src/webauthn/cose_key.dart';
import 'package:dispatch_server/src/webauthn/webauthn_exception.dart';
import 'package:test/test.dart';

import 'support/cbor_encoder.dart';
import 'support/soft_authenticator.dart';

Uint8List bytes(List<int> list) => Uint8List.fromList(list);

void main() {
  group('PasswordHasher', () {
    final hasher = PasswordHasher(cost: Argon2Cost.testing);

    test('produces PHC strings with a fresh salt each time', () async {
      final a = await hasher.hash('correct horse');
      final b = await hasher.hash('correct horse');
      expect(
        a,
        matches(RegExp(r'^\$argon2id\$v=19\$m=64,t=1,p=1\$[A-Za-z0-9+/]{22}\$[A-Za-z0-9+/]{43}$')),
      );
      expect(a, isNot(b));
      expect(await hasher.verify('correct horse', a), isTrue);
      expect(await hasher.verify('correct horse!', a), isFalse);
    });

    test('agrees with the reference implementation (libargon2)', () async {
      // Produced by libargon2 through argon2-cffi, for these exact inputs.
      const owasp =
          r'$argon2id$v=19$m=19456,t=2,p=1$ZGlzcGF0Y2gtc2FsdC0xNg$BLAMFhPhccphX315QbG83qT+UpWUFJdf/QdH50Ezw4Q';
      const small =
          r'$argon2id$v=19$m=64,t=1,p=1$c29tZXNhbHRzb21lc2FsdA$55PWTvddWPUD1GMbKxSff4ASfF85k9ibHJt4HlHQtBM';
      expect(await hasher.verify('correct horse battery staple', owasp), isTrue);
      expect(await hasher.verify('correct horse battery stapler', owasp), isFalse);
      expect(await hasher.verify('password', small), isTrue);
    });

    test('rejects malformed or out-of-bounds hashes instead of crashing', () async {
      for (final bad in [
        '',
        'plaintext',
        r'$argon2i$v=19$m=64,t=1,p=1$c2FsdHNhbHQ$aGFzaA',
        r'$argon2id$v=19$m=99999999,t=1,p=1$c2FsdHNhbHRzYWx0$aGFzaGhhc2hoYXNoaGFzaA',
      ]) {
        expect(await hasher.verify('password', bad), isFalse, reason: bad);
      }
    });

    test('asks for a rehash when the policy got stronger', () async {
      final weak = await hasher.hash('password');
      expect(PasswordHasher().needsRehash(weak), isTrue);
      expect(hasher.needsRehash(weak), isFalse);
    });
  });

  group('Tokens', () {
    test('are 256-bit, prefixed and recognisable', () {
      final access = Tokens.newAccessToken();
      final refresh = Tokens.newRefreshToken();
      expect(Tokens.looksValid(access, refresh: false), isTrue);
      expect(Tokens.looksValid(refresh, refresh: true), isTrue);
      expect(Tokens.looksValid(access, refresh: true), isFalse);
      expect(Tokens.looksValid("dsp_at_' OR 1=1 --", refresh: false), isFalse);
      expect(Tokens.hash(access), hasLength(32));
    });
  });

  group('bytes', () {
    test('strict base64url takes the URL-safe alphabet only', () {
      expect(base64UrlDecodeStrict('AQID'), [1, 2, 3]);
      expect(base64UrlDecodeStrict('AQI='), [1, 2], reason: 'optional padding is tolerated');
      expect(() => base64UrlDecodeStrict('AQ+/'), throwsFormatException, reason: 'standard base64');
      expect(() => base64UrlDecodeStrict('AQ ID'), throwsFormatException, reason: 'whitespace');
      expect(
        () => base64UrlDecodeStrict('AQIDB'),
        throwsFormatException,
        reason: 'impossible length',
      );
    });

    test('constantTimeEquals compares content and length', () {
      expect(constantTimeEquals([1, 2, 3], [1, 2, 3]), isTrue);
      expect(constantTimeEquals([1, 2, 3], [1, 2, 4]), isFalse);
      expect(constantTimeEquals([1, 2, 3], [1, 2]), isFalse);
    });
  });

  group('CborDecoder', () {
    test('decodes what WebAuthn uses', () {
      final value = CborDecoder.decodeAll(
        cbor({
          'fmt': 'none',
          1: -7,
          'list': [true, false, null],
          'bytes': bytes([1, 2]),
        }),
      );
      expect(value, {
        'fmt': 'none',
        1: -7,
        'list': [true, false, null],
        'bytes': [1, 2],
      });
    });

    final invalid = <String, List<int>>{
      'trailing bytes': [0x01, 0x02],
      'duplicate map keys': [0xa2, 0x01, 0x01, 0x01, 0x02],
      'indefinite lengths': [0x5f, 0x41, 0x00, 0xff],
      'tags': [0xc0, 0x01],
      'floats': [0xf9, 0x3c, 0x00],
      'lengths beyond the data': [0x58, 0x20, 0x00],
      'invalid UTF-8': [0x61, 0xff],
    };
    for (final MapEntry(key: what, value: data) in invalid.entries) {
      test('refuses $what', () {
        expect(() => CborDecoder.decodeAll(bytes(data)), throwsA(isA<CborException>()));
      });
    }

    test('refuses absurd nesting', () {
      final deep = bytes([...List.filled(40, 0x81), 0x00]);
      expect(() => CborDecoder.decodeAll(deep), throwsA(isA<CborException>()));
    });
  });

  group('AuthenticatorData', () {
    test('refuses BS without BE, and leftovers', () {
      final base = List<int>.filled(37, 0);
      expect(
        () => AuthenticatorData.parse(bytes([...base.sublist(0, 32), 0x15, 0, 0, 0, 0])),
        throwsA(isA<WebAuthnException>()),
      );
      expect(
        () => AuthenticatorData.parse(bytes([...base, 0x00])),
        throwsA(isA<WebAuthnException>()),
      );
      expect(
        () => AuthenticatorData.parse(bytes(base.sublist(0, 36))),
        throwsA(isA<WebAuthnException>()),
      );
    });
  });

  group('CoseKey', () {
    test('refuses a point that is not on P-256', () {
      final x = Uint8List(32)..[31] = 1;
      final y = Uint8List(32)..[31] = 1;
      expect(
        () => CoseKey.parse({1: 2, 3: -7, -1: 1, -2: x, -3: y}),
        throwsA(
          isA<WebAuthnException>().having((e) => e.reason, 'reason', contains('not on the curve')),
        ),
      );
    });

    test('refuses other curves and algorithms', () {
      expect(() => CoseKey.parse({1: 2, 3: -7, -1: 2}), throwsA(isA<WebAuthnException>()));
      expect(
        () => CoseKey.parse({1: 1, 3: -8}),
        throwsA(isA<WebAuthnException>()),
        reason: 'EdDSA is not offered',
      );
    });

    test('refuses RSA keys under 2048 bits', () {
      final modulus = Uint8List(128)..[0] = 0xc0; // 1024 bits
      expect(
        () => CoseKey.parse({
          1: 3,
          3: -257,
          -1: modulus,
          -2: bytes([1, 0, 1]),
        }),
        throwsA(isA<WebAuthnException>().having((e) => e.reason, 'reason', contains('2048'))),
      );
    });

    test('rejects non-minimal or trailing DER signatures', () {
      final device = SoftAuthenticator(origin: 'http://localhost:8787');
      final registration = device.create({
        'rp': {'id': 'localhost', 'name': 'x'},
        'user': {'id': 'AAAA', 'name': 'x', 'displayName': 'x'},
        'challenge': 'AAAA',
      });
      final attestation =
          CborDecoder.decodeAll(
                base64UrlDecodeStrict(
                  (registration['response']! as Map)['attestationObject'] as String,
                ),
              )!
              as Map;
      final authData = AuthenticatorData.parse(attestation['authData'] as Uint8List);
      final key = CoseKey.parse(authData.attestedCredential!.publicKey);
      final valid = SoftAuthenticator.derSignature(BigInt.one, BigInt.two);
      expect(key.verify(bytes([1]), valid), isFalse, reason: 'well-formed but wrong');
      expect(key.verify(bytes([1]), bytes([...valid, 0])), isFalse);
      expect(
        key.verify(bytes([1]), bytes([0x30, 0x06, 0x02, 0x02, 0x00, 0x01, 0x02, 0x01])),
        isFalse,
      );
    });
  });

  group('ServerConfig', () {
    ServerConfig parse(Map<String, String> env) => ServerConfig.fromEnvironment(env);

    test('defaults to local development', () {
      final config = parse({});
      expect(config.host, '127.0.0.1');
      expect(config.port, 8787);
      expect(config.relyingParty.id, 'localhost');
      expect(config.allowedWebOrigins, {'http://localhost:8787'});
    });

    test('requires HTTPS outside localhost', () {
      expect(
        () => parse({'DISPATCH_RP_ID': 'example.com', 'DISPATCH_ORIGINS': 'http://example.com'}),
        throwsA(isA<ConfigException>()),
      );
      final ok = parse({
        'DISPATCH_RP_ID': 'example.com',
        'DISPATCH_ORIGINS': 'https://app.example.com',
      });
      expect(ok.allowedWebOrigins, {'https://app.example.com'});
    });

    test('requires origins on the RP ID domain', () {
      expect(
        () => parse({'DISPATCH_RP_ID': 'example.com', 'DISPATCH_ORIGINS': 'https://example.org'}),
        throwsA(isA<ConfigException>()),
      );
      expect(
        () =>
            parse({'DISPATCH_RP_ID': 'example.com', 'DISPATCH_ORIGINS': 'https://badexample.com'}),
        throwsA(isA<ConfigException>()),
        reason: 'a suffix that is not a subdomain',
      );
    });

    test('refuses origins with a path', () {
      expect(
        () => parse({'DISPATCH_ORIGINS': 'http://localhost:8787/app'}),
        throwsA(isA<ConfigException>()),
      );
    });

    test('derives the Android origin from the certificate fingerprint', () {
      final fingerprint = List.filled(32, 'AB').join(':');
      final config = parse({
        'DISPATCH_ANDROID_CERT_SHA256': fingerprint,
        'DISPATCH_ANDROID_PACKAGE': 'com.example.app',
      });
      expect(
        config.relyingParty.origins,
        contains('android:apk-key-hash:${base64UrlNoPad(List.filled(32, 0xab))}'),
      );
      expect(
        config.allowedWebOrigins.any((o) => o.startsWith('android:')),
        isFalse,
        reason: 'not a CORS origin',
      );
    });
  });

  group('RateLimiter', () {
    test('allows a burst, then one request per refill interval', () {
      var now = DateTime.utc(2026);
      final limiter = RateLimiter.perPeriod(3, const Duration(minutes: 1), now: () => now);
      expect([for (var i = 0; i < 3; i++) limiter.take('ip')], [null, null, null]);
      final wait = limiter.take('ip');
      expect(wait, isNotNull);
      expect(wait!.inSeconds, inInclusiveRange(19, 20));
      expect(limiter.take('other ip'), isNull, reason: 'keys are independent');
      now = now.add(const Duration(seconds: 20));
      expect(limiter.take('ip'), isNull);
    });

    test('keeps memory bounded', () {
      final limiter = RateLimiter(capacity: 1, refillPerSecond: 1, maxKeys: 100);
      for (var i = 0; i < 1000; i++) {
        limiter.take('ip $i');
      }
      expect(limiter.trackedKeys, 100);
    });
  });

  group('LoginThrottle', () {
    test('locks after five failures, doubling up to fifteen minutes', () {
      var now = DateTime.utc(2026);
      final throttle = LoginThrottle(now: () => now);
      for (var i = 0; i < 5; i++) {
        throttle.recordFailure('a@example.com');
      }
      expect(throttle.lockedFor('a@example.com'), isNull);
      final locks = <int>[];
      for (var i = 0; i < 8; i++) {
        throttle.recordFailure('a@example.com');
        locks.add(throttle.lockedFor('a@example.com')!.inSeconds);
      }
      expect(locks, [30, 60, 120, 240, 480, 900, 900, 900]);

      now = now.add(const Duration(hours: 2));
      expect(
        throttle.lockedFor('a@example.com'),
        isNull,
        reason: 'forgotten after an hour of quiet',
      );
    });

    test('a success clears the record', () {
      final throttle = LoginThrottle(now: () => DateTime.utc(2026));
      for (var i = 0; i < 6; i++) {
        throttle.recordFailure('a@example.com');
      }
      throttle.recordSuccess('a@example.com');
      expect(throttle.lockedFor('a@example.com'), isNull);
    });
  });
}
