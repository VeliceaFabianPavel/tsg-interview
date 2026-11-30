import 'dart:typed_data';

import '../crypto/bytes.dart';
import '../http/api_error.dart';
import '../store/database.dart';
import '../store/records.dart';
import '../store/repositories.dart';
import '../webauthn/cose_key.dart';
import '../webauthn/webauthn_exception.dart';
import '../webauthn/webauthn_verifier.dart';

/// A WebAuthn ceremony handed to the client: an id to quote back, and the
/// options for `navigator.credentials.create()` / `.get()` in their JSON
/// form.
typedef CeremonyOptions = ({String ceremonyId, Map<String, Object?> publicKey});

/// Passkeys: adding one to an account, and signing in with one.
///
/// Every ceremony works the same way: the server makes a random challenge,
/// stores it for five minutes, and accepts exactly one answer to it (the
/// ceremony row is deleted as it is read). The answer is checked by
/// [WebAuthnVerifier].
class PasskeyService {
  PasskeyService(this._db, {required this._verifier, required this._now})
    : _passkeys = PasskeyRepository(_db),
      _users = UserRepository(_db),
      _ceremonies = CeremonyRepository(_db),
      _audit = AuditLog(_db);

  final AppDatabase _db;
  final WebAuthnVerifier _verifier;
  final DateTime Function() _now;
  final PasskeyRepository _passkeys;
  final UserRepository _users;
  final CeremonyRepository _ceremonies;
  final AuditLog _audit;

  static const ceremonyLifetime = Duration(minutes: 5);

  RelyingParty get _rp => _verifier.rp;

  // ---------------------------------------------------------------- adding

  CeremonyOptions registrationOptions(UserRecord user) {
    final existing = _passkeys.forUser(user.id);
    if (existing.length >= PasskeyRepository.maxPerUser) {
      throw const ApiError(
        409,
        'too_many_passkeys',
        'This account already has 20 passkeys. Remove one first.',
      );
    }
    final ceremony = _startCeremony('registration', userId: user.id);
    return (
      ceremonyId: ceremony.id,
      publicKey: {
        'rp': {'id': _rp.id, 'name': _rp.name},
        'user': {
          'id': base64UrlNoPad(user.userHandle),
          'name': user.email,
          'displayName': user.displayName,
        },
        'challenge': base64UrlNoPad(ceremony.challenge),
        'pubKeyCredParams': [
          for (final alg in CoseKey.supportedAlgorithms) {'type': 'public-key', 'alg': alg},
        ],
        'timeout': ceremonyLifetime.inMilliseconds,
        // No attestation: the device model is none of our business.
        'attestation': 'none',
        'authenticatorSelection': {
          // A discoverable credential ("passkey"): sign-in needs no email.
          'residentKey': 'required',
          'requireResidentKey': true,
          // Biometrics or the device PIN, every time.
          'userVerification': 'required',
        },
        // Do not create a second passkey on an authenticator that has one.
        'excludeCredentials': [
          for (final p in existing)
            {
              'type': 'public-key',
              'id': base64UrlNoPad(p.credentialId),
              'transports': p.transports,
            },
        ],
      },
    );
  }

  PasskeyRecord completeRegistration(
    UserRecord user, {
    required Object? ceremonyId,
    required Object? credential,
    required Object? name,
    String? ip,
  }) {
    final ceremony = _consume(ceremonyId, 'registration');
    if (ceremony.userId != user.id) throw _rejected;

    final VerifiedRegistration verified;
    try {
      verified = _verifier.verifyRegistration(
        expectedChallenge: ceremony.challenge,
        credential: credential,
      );
    } on WebAuthnException catch (e) {
      _audit.record('passkey_rejected', userId: user.id, ip: ip, detail: e.reason, at: _now());
      throw _rejected;
    }

    return _db.transaction(() {
      if (_passkeys.countForUser(user.id) >= PasskeyRepository.maxPerUser) {
        throw const ApiError(
          409,
          'too_many_passkeys',
          'This account already has 20 passkeys. Remove one first.',
        );
      }
      if (_passkeys.credentialExists(verified.credentialId)) {
        throw const ApiError(409, 'passkey_exists', 'This passkey is already registered.');
      }
      final record = PasskeyRecord(
        id: randomId(12),
        userId: user.id,
        credentialId: verified.credentialId,
        publicKey: verified.publicKey,
        algorithm: verified.algorithm,
        signCount: verified.signCount,
        transports: verified.transports,
        name: _passkeyName(name),
        backupEligible: verified.backupEligible,
        backedUp: verified.backedUp,
        createdAt: _now(),
      );
      _passkeys.insert(record);
      _audit.record(
        'passkey_added',
        userId: user.id,
        ip: ip,
        detail: record.id,
        at: record.createdAt,
      );
      return record;
    });
  }

  void delete(UserRecord user, String passkeyId, {String? ip}) {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(passkeyId) ||
        !_passkeys.delete(id: passkeyId, userId: user.id)) {
      throw const ApiError.notFound('This passkey does not exist.');
    }
    _audit.record('passkey_removed', userId: user.id, ip: ip, detail: passkeyId, at: _now());
  }

  List<PasskeyRecord> list(UserRecord user) => _passkeys.forUser(user.id);

  // --------------------------------------------------------------- sign-in

  CeremonyOptions signInOptions() {
    final ceremony = _startCeremony('authentication');
    return (
      ceremonyId: ceremony.id,
      publicKey: {
        'challenge': base64UrlNoPad(ceremony.challenge),
        'rpId': _rp.id,
        'timeout': ceremonyLifetime.inMilliseconds,
        'userVerification': 'required',
        // Empty: the authenticator offers every passkey it holds for this
        // site, and the user picks one. No email is asked for, so nothing
        // reveals which accounts exist.
        'allowCredentials': const <Object>[],
      },
    );
  }

  UserRecord completeSignIn({
    required Object? ceremonyId,
    required Object? credential,
    String? ip,
  }) {
    final ceremony = _consume(ceremonyId, 'authentication');

    final Uint8List credentialId;
    try {
      credentialId = _verifier.assertionCredentialId(credential);
    } on WebAuthnException {
      throw _rejected;
    }
    final passkey = _passkeys.byCredentialId(credentialId);
    final user = passkey == null ? null : _users.byId(passkey.userId);
    if (passkey == null || user == null) {
      _audit.record('sign_in_failed', ip: ip, detail: 'unknown passkey', at: _now());
      throw _rejected;
    }

    final VerifiedAssertion verified;
    try {
      verified = _verifier.verifyAssertion(
        expectedChallenge: ceremony.challenge,
        credential: credential,
        stored: StoredCredential(
          credentialId: passkey.credentialId,
          publicKey: passkey.publicKey,
          signCount: passkey.signCount,
          userHandle: user.userHandle,
        ),
      );
    } on WebAuthnException catch (e) {
      _audit.record(
        'sign_in_failed',
        userId: user.id,
        ip: ip,
        detail: 'passkey: ${e.reason}',
        at: _now(),
      );
      throw _rejected;
    }

    final now = _now();
    _passkeys.recordUse(
      passkey.id,
      signCount: verified.signCount,
      backedUp: verified.backedUp,
      at: now,
    );
    _audit.record('sign_in', userId: user.id, ip: ip, detail: 'passkey', at: now);
    return user;
  }

  void purgeExpired() => _ceremonies.purgeExpired(_now());

  // --------------------------------------------------------------- helpers

  /// The most ceremonies waiting at once; beyond it the server refuses new
  /// ones rather than grow without bound.
  static const maxPendingCeremonies = 10000;

  CeremonyRecord _startCeremony(String kind, {String? userId}) {
    if (_ceremonies.pendingCount() >= maxPendingCeremonies) {
      _ceremonies.purgeExpired(_now());
      if (_ceremonies.pendingCount() >= maxPendingCeremonies) {
        throw const ApiError(503, 'busy', 'The server is busy. Please try again in a minute.');
      }
    }
    final record = CeremonyRecord(
      id: randomId(),
      kind: kind,
      userId: userId,
      challenge: randomBytes(32),
      expiresAt: _now().add(ceremonyLifetime),
    );
    _ceremonies.insert(record);
    return record;
  }

  CeremonyRecord _consume(Object? ceremonyId, String kind) {
    if (ceremonyId is! String || !RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(ceremonyId)) {
      throw _expired;
    }
    final ceremony = _ceremonies.consume(ceremonyId);
    if (ceremony == null || ceremony.kind != kind || !_now().isBefore(ceremony.expiresAt)) {
      throw _expired;
    }
    return ceremony;
  }

  static String _passkeyName(Object? value) {
    final name = value is String ? value.trim().replaceAll(RegExp(r'\s+'), ' ') : '';
    if (name.isEmpty) return 'Passkey';
    if (name.length > 60 || RegExp(r'[\x00-\x1F\x7F<>]').hasMatch(name)) {
      throw const ApiError.badRequest(
        'A passkey name can have up to 60 characters, without < or >.',
      );
    }
    return name;
  }

  static const _rejected = ApiError.unauthorized(
    'This passkey could not be verified.',
    'passkey_rejected',
  );
  static const _expired = ApiError(
    400,
    'ceremony_expired',
    'The passkey request expired. Please try again.',
  );
}
