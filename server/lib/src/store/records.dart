import 'dart:typed_data';

/// Rows of the database, as plain Dart objects.

class UserRecord {
  UserRecord({
    required this.id,
    required this.email,
    required this.displayName,
    required this.passwordHash,
    required this.userHandle,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String displayName;
  final String passwordHash;

  /// The WebAuthn user handle: 32 random bytes, never the email or id, so
  /// a passkey reveals nothing about the account it belongs to.
  final Uint8List userHandle;
  final DateTime createdAt;

  Map<String, Object?> toPublicJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

class PasskeyRecord {
  PasskeyRecord({
    required this.id,
    required this.userId,
    required this.credentialId,
    required this.publicKey,
    required this.algorithm,
    required this.signCount,
    required this.transports,
    required this.name,
    required this.backupEligible,
    required this.backedUp,
    required this.createdAt,
    this.lastUsedAt,
  });

  final String id;
  final String userId;
  final Uint8List credentialId;
  final Uint8List publicKey;
  final int algorithm;
  final int signCount;
  final List<String> transports;
  final String name;
  final bool backupEligible;
  final bool backedUp;
  final DateTime createdAt;
  final DateTime? lastUsedAt;

  Map<String, Object?> toPublicJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'lastUsedAt': lastUsedAt?.toUtc().toIso8601String(),
    'syncable': backupEligible,
  };
}

class SessionRecord {
  SessionRecord({
    required this.id,
    required this.userId,
    required this.accessExpiresAt,
    required this.refreshExpiresAt,
    required this.absoluteExpiresAt,
    required this.client,
    required this.authMethod,
    required this.createdAt,
    this.rotatedAt,
    this.revokedAt,
  });

  final String id;
  final String userId;
  final DateTime accessExpiresAt;
  final DateTime refreshExpiresAt;
  final DateTime absoluteExpiresAt;
  final String client;
  final String authMethod;
  final DateTime createdAt;

  /// When the refresh token was last rotated.
  final DateTime? rotatedAt;
  final DateTime? revokedAt;
}

class CeremonyRecord {
  CeremonyRecord({
    required this.id,
    required this.kind,
    required this.challenge,
    required this.expiresAt,
    this.userId,
  });

  final String id;
  final String kind;
  final String? userId;
  final Uint8List challenge;
  final DateTime expiresAt;
}

DateTime fromMillis(Object? value) =>
    DateTime.fromMillisecondsSinceEpoch(value! as int, isUtc: true);

DateTime? fromMillisOrNull(Object? value) => value == null ? null : fromMillis(value);
