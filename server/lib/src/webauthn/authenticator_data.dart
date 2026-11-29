import 'dart:typed_data';

import 'cbor.dart';
import 'webauthn_exception.dart';

/// The credential created by a registration: its id and public key.
class AttestedCredential {
  AttestedCredential({
    required this.aaguid,
    required this.credentialId,
    required this.publicKey,
    required this.publicKeyBytes,
  });

  /// Identifies the authenticator model (all zeros for most passkeys).
  final Uint8List aaguid;
  final Uint8List credentialId;

  /// The COSE key as decoded CBOR.
  final Map<Object?, Object?> publicKey;

  /// The COSE key exactly as the authenticator encoded it; this is what is
  /// stored.
  final Uint8List publicKeyBytes;
}

/// The authenticator data of WebAuthn (§6.1): what the authenticator
/// signs, besides the hash of the client data.
class AuthenticatorData {
  AuthenticatorData._({
    required this.raw,
    required this.rpIdHash,
    required this.flags,
    required this.signCount,
    this.attestedCredential,
  });

  /// Bit 0: the user was present (touched, clicked).
  static const flagUserPresent = 0x01;

  /// Bit 2: the user was verified (biometrics, PIN).
  static const flagUserVerified = 0x04;

  /// Bit 3: the credential may be backed up (a synced passkey).
  static const flagBackupEligible = 0x08;

  /// Bit 4: the credential is backed up right now.
  static const flagBackedUp = 0x10;

  /// Bit 6: attested credential data follows.
  static const flagAttestedData = 0x40;

  /// Bit 7: extension data follows.
  static const flagExtensions = 0x80;

  final Uint8List raw;
  final Uint8List rpIdHash;
  final int flags;
  final int signCount;
  final AttestedCredential? attestedCredential;

  bool get userPresent => flags & flagUserPresent != 0;
  bool get userVerified => flags & flagUserVerified != 0;
  bool get backupEligible => flags & flagBackupEligible != 0;
  bool get backedUp => flags & flagBackedUp != 0;

  static const _maxCredentialIdLength = 1023;

  /// Parses and checks the structure. Every byte must be accounted for.
  static AuthenticatorData parse(Uint8List data) {
    if (data.length < 37) throw WebAuthnException('authenticator data too short');
    final view = ByteData.sublistView(data);
    final rpIdHash = Uint8List.fromList(data.sublist(0, 32));
    final flags = data[32];
    final signCount = view.getUint32(33);
    var offset = 37;

    if (flags & flagBackedUp != 0 && flags & flagBackupEligible == 0) {
      // §6.1: BS may only be set together with BE.
      throw WebAuthnException('backup state without backup eligibility');
    }

    AttestedCredential? credential;
    if (flags & flagAttestedData != 0) {
      if (data.length < offset + 18) throw WebAuthnException('attested data too short');
      final aaguid = Uint8List.fromList(data.sublist(offset, offset + 16));
      offset += 16;
      final idLength = view.getUint16(offset);
      offset += 2;
      if (idLength == 0 || idLength > _maxCredentialIdLength || data.length < offset + idLength) {
        throw WebAuthnException('bad credential id length');
      }
      final credentialId = Uint8List.fromList(data.sublist(offset, offset + idLength));
      offset += idLength;
      final decoder = CborDecoder(data, offset);
      final Object? key;
      try {
        key = decoder.next();
      } on CborException catch (e) {
        throw WebAuthnException('bad credential public key: ${e.message}');
      }
      if (key is! Map<Object?, Object?>) {
        throw WebAuthnException('credential public key is not a map');
      }
      final keyBytes = Uint8List.fromList(data.sublist(offset, decoder.offset));
      offset = decoder.offset;
      credential = AttestedCredential(
        aaguid: aaguid,
        credentialId: credentialId,
        publicKey: key,
        publicKeyBytes: keyBytes,
      );
    }

    if (flags & flagExtensions != 0) {
      final decoder = CborDecoder(data, offset);
      try {
        final extensions = decoder.next();
        if (extensions is! Map) throw WebAuthnException('extensions are not a map');
      } on CborException catch (e) {
        throw WebAuthnException('bad extensions: ${e.message}');
      }
      offset = decoder.offset;
    }

    if (offset != data.length) throw WebAuthnException('trailing bytes in authenticator data');

    return AuthenticatorData._(
      raw: data,
      rpIdHash: rpIdHash,
      flags: flags,
      signCount: signCount,
      attestedCredential: credential,
    );
  }
}
