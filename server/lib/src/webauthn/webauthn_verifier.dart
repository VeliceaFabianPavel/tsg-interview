import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../crypto/bytes.dart';
import 'authenticator_data.dart';
import 'cbor.dart';
import 'cose_key.dart';
import 'webauthn_exception.dart';

/// Who the relying party is, and which origins may use its passkeys.
class RelyingParty {
  const RelyingParty({required this.id, required this.name, required this.origins});

  /// The RP ID: the domain the passkeys are bound to (e.g. `example.com`,
  /// or `localhost` in development).
  final String id;
  final String name;

  /// Origins allowed in `clientDataJSON`: web origins such as
  /// `https://example.com`, and `android:apk-key-hash:<hash>` for the
  /// Android app.
  final Set<String> origins;

  Uint8List get idHash => Uint8List.fromList(sha256.convert(utf8.encode(id)).bytes);
}

/// A passkey accepted at registration, ready to be stored.
class VerifiedRegistration {
  VerifiedRegistration({
    required this.credentialId,
    required this.publicKey,
    required this.algorithm,
    required this.signCount,
    required this.transports,
    required this.backupEligible,
    required this.backedUp,
  });

  final Uint8List credentialId;

  /// The COSE key bytes, as the authenticator encoded them.
  final Uint8List publicKey;
  final int algorithm;
  final int signCount;
  final List<String> transports;
  final bool backupEligible;
  final bool backedUp;
}

/// An assertion accepted at sign-in.
class VerifiedAssertion {
  VerifiedAssertion({required this.signCount, required this.backedUp});

  final int signCount;
  final bool backedUp;
}

/// A stored passkey, as the verifier needs it.
class StoredCredential {
  StoredCredential({
    required this.credentialId,
    required this.publicKey,
    required this.signCount,
    required this.userHandle,
  });

  final Uint8List credentialId;
  final Uint8List publicKey;
  final int signCount;
  final Uint8List userHandle;
}

/// Verifies WebAuthn registrations and assertions, following the
/// "Registering a New Credential" (§7.1) and "Verifying an Authentication
/// Assertion" (§7.2) procedures of WebAuthn Level 3.
///
/// What is checked, in short:
///
/// * the client data: ceremony type, challenge (single-use, compared in
///   constant time), origin (allow-list), not a cross-origin iframe;
/// * the authenticator data: RP ID hash, user present **and** user
///   verified (biometric or PIN: a passkey alone is two factors), backup
///   flags consistent, structure fully consumed;
/// * at registration: a supported, well-formed key (ES256 on the curve, or
///   RSA ≥ 2048 bits), credential id equal to `rawId`;
/// * at sign-in: the signature over `authenticatorData ‖ SHA-256(clientDataJSON)`,
///   the user handle, and the signature counter (a counter that goes
///   backwards reveals a cloned authenticator).
///
/// Attestation statements are not verified: the server asks for
/// `attestation: "none"`, as recommended for passkeys in consumer apps
/// (attestation identifies the device model, which is a privacy cost with
/// no benefit here).
class WebAuthnVerifier {
  const WebAuthnVerifier(this.rp);

  final RelyingParty rp;

  VerifiedRegistration verifyRegistration({
    required Uint8List expectedChallenge,
    required Object? credential,
  }) {
    final json = _object(credential, 'credential');
    final rawId = _b64(json['rawId'], 'rawId');
    if (json['type'] != 'public-key') throw WebAuthnException('type is not public-key');
    if (json['id'] != base64UrlNoPad(rawId)) throw WebAuthnException('id does not match rawId');
    final response = _object(json['response'], 'response');
    final clientDataJson = _b64(response['clientDataJSON'], 'clientDataJSON');
    final attestationObject = _b64(response['attestationObject'], 'attestationObject');

    _verifyClientData(clientDataJson, 'webauthn.create', expectedChallenge);

    final Object? attestation;
    try {
      attestation = CborDecoder.decodeAll(attestationObject);
    } on CborException catch (e) {
      throw WebAuthnException('bad attestation object: ${e.message}');
    }
    if (attestation is! Map<Object?, Object?>) {
      throw WebAuthnException('attestation object is not a map');
    }
    final fmt = attestation['fmt'];
    final authDataBytes = attestation['authData'];
    if (fmt is! String || authDataBytes is! Uint8List || attestation['attStmt'] is! Map) {
      throw WebAuthnException('incomplete attestation object');
    }

    final authData = AuthenticatorData.parse(authDataBytes);
    _verifyAuthData(authData);
    final attested = authData.attestedCredential;
    if (attested == null) throw WebAuthnException('no attested credential');
    if (!constantTimeEquals(attested.credentialId, rawId)) {
      throw WebAuthnException('credential id does not match rawId');
    }
    final key = CoseKey.parse(attested.publicKey);

    final transports = response['transports'];
    return VerifiedRegistration(
      credentialId: attested.credentialId,
      publicKey: attested.publicKeyBytes,
      algorithm: key.algorithm,
      signCount: authData.signCount,
      transports: transports is List
          ? [
              for (final t in transports)
                if (t is String && _knownTransports.contains(t)) t,
            ]
          : const [],
      backupEligible: authData.backupEligible,
      backedUp: authData.backedUp,
    );
  }

  /// The credential id of an assertion, to find the stored passkey before
  /// calling [verifyAssertion].
  Uint8List assertionCredentialId(Object? credential) {
    final json = _object(credential, 'credential');
    final rawId = _b64(json['rawId'], 'rawId');
    if (json['id'] != base64UrlNoPad(rawId)) throw WebAuthnException('id does not match rawId');
    return rawId;
  }

  VerifiedAssertion verifyAssertion({
    required Uint8List expectedChallenge,
    required Object? credential,
    required StoredCredential stored,
  }) {
    final json = _object(credential, 'credential');
    if (json['type'] != 'public-key') throw WebAuthnException('type is not public-key');
    final rawId = _b64(json['rawId'], 'rawId');
    if (!constantTimeEquals(rawId, stored.credentialId)) {
      throw WebAuthnException('credential mismatch');
    }
    final response = _object(json['response'], 'response');
    final clientDataJson = _b64(response['clientDataJSON'], 'clientDataJSON');
    final authDataBytes = _b64(response['authenticatorData'], 'authenticatorData');
    final signature = _b64(response['signature'], 'signature');
    final userHandle = response['userHandle'];

    // Discoverable credentials always return the user handle; it must be
    // the one of the account that owns this passkey.
    if (userHandle is! String ||
        !constantTimeEquals(_b64(userHandle, 'userHandle'), stored.userHandle)) {
      throw WebAuthnException('user handle mismatch');
    }

    _verifyClientData(clientDataJson, 'webauthn.get', expectedChallenge);
    final authData = AuthenticatorData.parse(authDataBytes);
    _verifyAuthData(authData);
    if (authData.attestedCredential != null) {
      throw WebAuthnException('unexpected attested data in assertion');
    }

    final key = CoseKey.parse(_decodeKey(stored.publicKey));
    final signed = Uint8List.fromList([...authDataBytes, ...sha256.convert(clientDataJson).bytes]);
    if (!key.verify(signed, signature)) throw WebAuthnException('bad signature');

    // §7.2 step 22: if either counter is non-zero, the new one must be
    // greater. Synced passkeys report 0 forever, which is allowed.
    final next = authData.signCount;
    if ((next != 0 || stored.signCount != 0) && next <= stored.signCount) {
      throw WebAuthnException('signature counter did not increase: possible cloned authenticator');
    }
    return VerifiedAssertion(signCount: next, backedUp: authData.backedUp);
  }

  void _verifyClientData(Uint8List bytes, String type, Uint8List expectedChallenge) {
    final Object? data;
    try {
      data = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw WebAuthnException('client data is not JSON');
    }
    if (data is! Map<String, dynamic>) throw WebAuthnException('client data is not an object');
    if (data['type'] != type) throw WebAuthnException('wrong ceremony type ${data['type']}');
    final challenge = data['challenge'];
    if (challenge is! String ||
        !constantTimeEquals(_b64(challenge, 'challenge'), expectedChallenge)) {
      throw WebAuthnException('challenge mismatch');
    }
    final origin = data['origin'];
    if (origin is! String || !rp.origins.contains(origin)) {
      throw WebAuthnException('origin not allowed: $origin');
    }
    if (data['crossOrigin'] == true) throw WebAuthnException('cross-origin ceremony');
    final topOrigin = data['topOrigin'];
    if (topOrigin != null && topOrigin != origin) {
      throw WebAuthnException('embedded in another origin');
    }
  }

  void _verifyAuthData(AuthenticatorData data) {
    if (!constantTimeEquals(data.rpIdHash, rp.idHash)) {
      throw WebAuthnException('RP ID hash mismatch');
    }
    if (!data.userPresent) throw WebAuthnException('user not present');
    if (!data.userVerified) throw WebAuthnException('user not verified');
  }

  static Map<Object?, Object?> _decodeKey(Uint8List bytes) {
    try {
      final key = CborDecoder.decodeAll(bytes);
      if (key is Map<Object?, Object?>) return key;
    } on CborException {
      // fall through
    }
    throw WebAuthnException('stored key is unreadable');
  }

  static Map<String, dynamic> _object(Object? value, String name) {
    if (value is Map<String, dynamic>) return value;
    throw WebAuthnException('$name is not an object');
  }

  static Uint8List _b64(Object? value, String name) {
    if (value is! String || value.isEmpty || value.length > 16384) {
      throw WebAuthnException('$name is missing or too long');
    }
    try {
      return base64UrlDecodeStrict(value);
    } on FormatException {
      throw WebAuthnException('$name is not base64url');
    }
  }

  static const _knownTransports = {'usb', 'nfc', 'ble', 'internal', 'hybrid', 'smart-card'};
}
