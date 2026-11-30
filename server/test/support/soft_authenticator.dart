import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dispatch_server/src/crypto/bytes.dart';
import 'package:pointycastle/export.dart';

import 'cbor_encoder.dart';

/// A software passkey authenticator for tests: it creates P-256 key pairs
/// and answers WebAuthn ceremonies exactly as a platform authenticator
/// would, and can be told to misbehave in specific ways.
class SoftAuthenticator {
  SoftAuthenticator({required this.origin, this.backupEligible = true});

  /// The origin the "browser" reports in `clientDataJSON`.
  String origin;
  final bool backupEligible;

  final _credentials = <String, _Credential>{};

  /// Builds a `RegistrationResponseJSON` for creation [options].
  Map<String, Object?> create(
    Map<String, dynamic> options, {
    bool userVerified = true,
    String? overrideRpId,
    String? overrideChallenge,
    String type = 'webauthn.create',
    int signCount = 0,
    bool crossOrigin = false,
  }) {
    final rp = options['rp'] as Map<String, dynamic>;
    final user = options['user'] as Map<String, dynamic>;
    final keyPair = _generateKeyPair();
    final credentialId = randomBytes(16);
    final id = base64UrlNoPad(credentialId);
    final rpId = overrideRpId ?? rp['id'] as String;
    _credentials[id] = _Credential(
      id: credentialId,
      rpId: rp['id'] as String,
      userHandle: base64UrlDecodeStrict(user['id'] as String),
      privateKey: keyPair.privateKey as ECPrivateKey,
      signCount: signCount,
    );

    final publicKey = keyPair.publicKey as ECPublicKey;
    final coseKey = cbor({
      1: 2,
      3: -7,
      -1: 1,
      -2: _fixed(publicKey.Q!.x!.toBigInteger()!),
      -3: _fixed(publicKey.Q!.y!.toBigInteger()!),
    });
    final authData = BytesBuilder()
      ..add(sha256.convert(utf8.encode(rpId)).bytes)
      ..addByte(_flags(userVerified: userVerified, attested: true))
      ..add(_uint32(signCount))
      ..add(Uint8List(16)) // AAGUID: zeros, as with "none" attestation
      ..add([credentialId.length >> 8, credentialId.length & 0xff])
      ..add(credentialId)
      ..add(coseKey);
    final attestationObject = cbor({
      'fmt': 'none',
      'attStmt': <Object?, Object?>{},
      'authData': authData.toBytes(),
    });

    return {
      'id': id,
      'rawId': id,
      'type': 'public-key',
      'response': {
        'clientDataJSON': _clientData(
          type,
          overrideChallenge ?? options['challenge'] as String,
          crossOrigin,
        ),
        'attestationObject': base64UrlNoPad(attestationObject),
        'transports': ['internal', 'hybrid'],
      },
      'clientExtensionResults': <String, Object?>{},
    };
  }

  /// Builds an `AuthenticationResponseJSON` for request [options], with
  /// the passkey [credentialId] (default: the first one created).
  Map<String, Object?> get(
    Map<String, dynamic> options, {
    String? credentialId,
    bool userVerified = true,
    bool userPresent = true,
    String? overrideChallenge,
    String? overrideUserHandle,
    int? overrideSignCount,
    bool corruptSignature = false,
    String type = 'webauthn.get',
  }) {
    final credential = _credentials[credentialId ?? _credentials.keys.first]!;
    final rpId = options['rpId'] as String? ?? credential.rpId;
    credential.signCount =
        overrideSignCount ?? (credential.signCount == 0 ? 0 : credential.signCount + 1);

    final authData =
        (BytesBuilder()
              ..add(sha256.convert(utf8.encode(rpId)).bytes)
              ..addByte(_flags(userVerified: userVerified, userPresent: userPresent))
              ..add(_uint32(credential.signCount)))
            .toBytes();
    final clientData = _clientData(
      type,
      overrideChallenge ?? options['challenge'] as String,
      false,
    );
    final signed = Uint8List.fromList([
      ...authData,
      ...sha256.convert(base64UrlDecodeStrict(clientData)).bytes,
    ]);
    final signature = _sign(credential.privateKey, signed);
    if (corruptSignature) signature[signature.length - 1] ^= 0x01;

    final id = base64UrlNoPad(credential.id);
    return {
      'id': id,
      'rawId': id,
      'type': 'public-key',
      'response': {
        'clientDataJSON': clientData,
        'authenticatorData': base64UrlNoPad(authData),
        'signature': base64UrlNoPad(signature),
        'userHandle': overrideUserHandle ?? base64UrlNoPad(credential.userHandle),
      },
      'clientExtensionResults': <String, Object?>{},
    };
  }

  /// Makes the next assertion of [credentialId] start counting from [value]
  /// (to simulate an authenticator with a counter, or a cloned one).
  void setSignCount(String credentialId, int value) =>
      _credentials[credentialId]!.signCount = value;

  String _clientData(String type, String challenge, bool crossOrigin) => base64UrlNoPad(
    utf8.encode(
      jsonEncode({
        'type': type,
        'challenge': challenge,
        'origin': origin,
        'crossOrigin': crossOrigin,
      }),
    ),
  );

  int _flags({required bool userVerified, bool userPresent = true, bool attested = false}) {
    var flags = 0;
    if (userPresent) flags |= 0x01;
    if (userVerified) flags |= 0x04;
    if (backupEligible) flags |= 0x08 | 0x10;
    if (attested) flags |= 0x40;
    return flags;
  }

  static List<int> _uint32(int value) => [
    (value >> 24) & 0xff,
    (value >> 16) & 0xff,
    (value >> 8) & 0xff,
    value & 0xff,
  ];

  static Uint8List _fixed(BigInt value) {
    final bytes = Uint8List(32);
    var v = value;
    for (var i = 31; i >= 0; i--) {
      bytes[i] = (v & BigInt.from(0xff)).toInt();
      v >>= 8;
    }
    return bytes;
  }

  static AsymmetricKeyPair<PublicKey, PrivateKey> _generateKeyPair() {
    final random = FortunaRandom()
      ..seed(
        KeyParameter(Uint8List.fromList(List.generate(32, (_) => Random.secure().nextInt(256)))),
      );
    final generator = ECKeyGenerator()
      ..init(ParametersWithRandom(ECKeyGeneratorParameters(ECCurve_secp256r1()), random));
    return generator.generateKeyPair();
  }

  /// ECDSA P-256 / SHA-256, DER-encoded like a real authenticator.
  static Uint8List _sign(ECPrivateKey key, Uint8List data) {
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(true, PrivateKeyParameter<ECPrivateKey>(key));
    final signature = signer.generateSignature(data) as ECSignature;
    return derSignature(signature.r, signature.s);
  }

  static Uint8List derSignature(BigInt r, BigInt s) {
    List<int> integer(BigInt value) {
      var bytes = _fixed(value).toList();
      while (bytes.length > 1 && bytes[0] == 0 && bytes[1] & 0x80 == 0) {
        bytes = bytes.sublist(1);
      }
      if (bytes[0] & 0x80 != 0) bytes = [0, ...bytes];
      return [0x02, bytes.length, ...bytes];
    }

    final body = [...integer(r), ...integer(s)];
    return Uint8List.fromList([0x30, body.length, ...body]);
  }
}

class _Credential {
  _Credential({
    required this.id,
    required this.rpId,
    required this.userHandle,
    required this.privateKey,
    required this.signCount,
  });

  final Uint8List id;
  final String rpId;
  final Uint8List userHandle;
  final ECPrivateKey privateKey;
  int signCount;
}
