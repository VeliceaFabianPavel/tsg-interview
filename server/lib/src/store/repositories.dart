import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'database.dart';
import 'records.dart';

/// Data access, one small class per table. Every statement uses bound
/// parameters.

class UserRepository {
  UserRepository(this._store);
  final AppDatabase _store;
  Database get _db => _store.db;

  void insert(UserRecord user) => _db.execute(
    'INSERT INTO users (id, email, display_name, password_hash, user_handle, created_at) VALUES (?, ?, ?, ?, ?, ?)',
    [
      user.id,
      user.email,
      user.displayName,
      user.passwordHash,
      user.userHandle,
      user.createdAt.millisecondsSinceEpoch,
    ],
  );

  UserRecord? byEmail(String email) => _one('SELECT * FROM users WHERE email = ?', [email]);

  UserRecord? byId(String id) => _one('SELECT * FROM users WHERE id = ?', [id]);

  UserRecord? byUserHandle(Uint8List handle) =>
      _one('SELECT * FROM users WHERE user_handle = ?', [handle]);

  void updatePasswordHash(String id, String hash) =>
      _db.execute('UPDATE users SET password_hash = ? WHERE id = ?', [hash, id]);

  UserRecord? _one(String sql, List<Object?> args) {
    final rows = _db.select(sql, args);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return UserRecord(
      id: r['id'] as String,
      email: r['email'] as String,
      displayName: r['display_name'] as String,
      passwordHash: r['password_hash'] as String,
      userHandle: r['user_handle'] as Uint8List,
      createdAt: fromMillis(r['created_at']),
    );
  }
}

class PasskeyRepository {
  PasskeyRepository(this._store);
  final AppDatabase _store;
  Database get _db => _store.db;

  /// The most passkeys one account may hold.
  static const maxPerUser = 20;

  void insert(PasskeyRecord p) => _db.execute(
    'INSERT INTO passkeys (id, user_id, credential_id, public_key, algorithm, sign_count, transports, name, '
    'backup_eligible, backed_up, created_at, last_used_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      p.id,
      p.userId,
      p.credentialId,
      p.publicKey,
      p.algorithm,
      p.signCount,
      p.transports.join(','),
      p.name,
      p.backupEligible ? 1 : 0,
      p.backedUp ? 1 : 0,
      p.createdAt.millisecondsSinceEpoch,
      p.lastUsedAt?.millisecondsSinceEpoch,
    ],
  );

  List<PasskeyRecord> forUser(String userId) => _db
      .select('SELECT * FROM passkeys WHERE user_id = ? ORDER BY created_at', [userId])
      .map(_map)
      .toList();

  int countForUser(String userId) =>
      _db.select('SELECT COUNT(*) AS n FROM passkeys WHERE user_id = ?', [userId]).first['n']
          as int;

  PasskeyRecord? byCredentialId(Uint8List credentialId) {
    final rows = _db.select('SELECT * FROM passkeys WHERE credential_id = ?', [credentialId]);
    return rows.isEmpty ? null : _map(rows.first);
  }

  bool credentialExists(Uint8List credentialId) =>
      _db.select('SELECT 1 FROM passkeys WHERE credential_id = ?', [credentialId]).isNotEmpty;

  void recordUse(
    String id, {
    required int signCount,
    required bool backedUp,
    required DateTime at,
  }) => _db.execute(
    'UPDATE passkeys SET sign_count = ?, backed_up = ?, last_used_at = ? WHERE id = ?',
    [signCount, backedUp ? 1 : 0, at.millisecondsSinceEpoch, id],
  );

  /// Deletes a passkey of [userId]. Returns `false` when it does not exist
  /// or belongs to someone else (both look the same to the caller).
  bool delete({required String id, required String userId}) {
    _db.execute('DELETE FROM passkeys WHERE id = ? AND user_id = ?', [id, userId]);
    return _db.updatedRows == 1;
  }

  PasskeyRecord _map(Row r) => PasskeyRecord(
    id: r['id'] as String,
    userId: r['user_id'] as String,
    credentialId: r['credential_id'] as Uint8List,
    publicKey: r['public_key'] as Uint8List,
    algorithm: r['algorithm'] as int,
    signCount: r['sign_count'] as int,
    transports: (r['transports'] as String).split(',').where((t) => t.isNotEmpty).toList(),
    name: r['name'] as String,
    backupEligible: r['backup_eligible'] == 1,
    backedUp: r['backed_up'] == 1,
    createdAt: fromMillis(r['created_at']),
    lastUsedAt: fromMillisOrNull(r['last_used_at']),
  );
}

class SessionRepository {
  SessionRepository(this._store);
  final AppDatabase _store;
  Database get _db => _store.db;

  void insert({
    required String id,
    required String userId,
    required Uint8List accessHash,
    required DateTime accessExpiresAt,
    required Uint8List refreshHash,
    required DateTime refreshExpiresAt,
    required DateTime absoluteExpiresAt,
    required String client,
    required String authMethod,
    required DateTime now,
  }) => _db.execute(
    'INSERT INTO sessions (id, user_id, access_hash, access_expires_at, refresh_hash, refresh_expires_at, '
    'absolute_expires_at, client, auth_method, created_at, last_used_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      id,
      userId,
      accessHash,
      accessExpiresAt.millisecondsSinceEpoch,
      refreshHash,
      refreshExpiresAt.millisecondsSinceEpoch,
      absoluteExpiresAt.millisecondsSinceEpoch,
      client,
      authMethod,
      now.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
    ],
  );

  SessionRecord? byAccessHash(Uint8List hash) =>
      _one('SELECT * FROM sessions WHERE access_hash = ?', [hash]);

  SessionRecord? byRefreshHash(Uint8List hash) =>
      _one('SELECT * FROM sessions WHERE refresh_hash = ?', [hash]);

  SessionRecord? byPreviousRefreshHash(Uint8List hash) =>
      _one('SELECT * FROM sessions WHERE previous_refresh_hash = ?', [hash]);

  /// Replaces the token pair of a session (rotation). The old refresh hash
  /// is kept to recognise a replay of it.
  void rotate({
    required String id,
    required Uint8List oldRefreshHash,
    required Uint8List accessHash,
    required DateTime accessExpiresAt,
    required Uint8List refreshHash,
    required DateTime refreshExpiresAt,
    required DateTime now,
  }) {
    _db.execute(
      'UPDATE sessions SET access_hash = ?, access_expires_at = ?, refresh_hash = ?, previous_refresh_hash = ?, '
      'refresh_expires_at = ?, last_used_at = ?, rotated_at = ? WHERE id = ? AND refresh_hash = ? AND revoked_at IS NULL',
      [
        accessHash,
        accessExpiresAt.millisecondsSinceEpoch,
        refreshHash,
        oldRefreshHash,
        refreshExpiresAt.millisecondsSinceEpoch,
        now.millisecondsSinceEpoch,
        now.millisecondsSinceEpoch,
        id,
        oldRefreshHash,
      ],
    );
    if (_db.updatedRows != 1) throw StateError('session changed concurrently');
  }

  void revoke(String id, DateTime now) => _db.execute(
    'UPDATE sessions SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL',
    [now.millisecondsSinceEpoch, id],
  );

  int revokeAllForUser(String userId, DateTime now) {
    _db.execute('UPDATE sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL', [
      now.millisecondsSinceEpoch,
      userId,
    ]);
    return _db.updatedRows;
  }

  /// Deletes sessions that ended more than a week ago.
  void purge(DateTime now) {
    final cutoff = now.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    _db.execute(
      'DELETE FROM sessions WHERE (revoked_at IS NOT NULL AND revoked_at < ?) OR refresh_expires_at < ? OR absolute_expires_at < ?',
      [cutoff, cutoff, cutoff],
    );
  }

  SessionRecord? _one(String sql, List<Object?> args) {
    final rows = _db.select(sql, args);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return SessionRecord(
      id: r['id'] as String,
      userId: r['user_id'] as String,
      accessExpiresAt: fromMillis(r['access_expires_at']),
      refreshExpiresAt: fromMillis(r['refresh_expires_at']),
      absoluteExpiresAt: fromMillis(r['absolute_expires_at']),
      client: r['client'] as String,
      authMethod: r['auth_method'] as String,
      createdAt: fromMillis(r['created_at']),
      rotatedAt: fromMillisOrNull(r['rotated_at']),
      revokedAt: fromMillisOrNull(r['revoked_at']),
    );
  }
}

class CeremonyRepository {
  CeremonyRepository(this._store);
  final AppDatabase _store;
  Database get _db => _store.db;

  void insert(CeremonyRecord c) => _db.execute(
    'INSERT INTO ceremonies (id, kind, user_id, challenge, expires_at) VALUES (?, ?, ?, ?, ?)',
    [c.id, c.kind, c.userId, c.challenge, c.expiresAt.millisecondsSinceEpoch],
  );

  /// Removes the ceremony and returns it: a challenge can be answered once
  /// only, even by two concurrent requests.
  CeremonyRecord? consume(String id) {
    final rows = _db.select('DELETE FROM ceremonies WHERE id = ? RETURNING *', [id]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return CeremonyRecord(
      id: r['id'] as String,
      kind: r['kind'] as String,
      userId: r['user_id'] as String?,
      challenge: r['challenge'] as Uint8List,
      expiresAt: fromMillis(r['expires_at']),
    );
  }

  void purgeExpired(DateTime now) =>
      _db.execute('DELETE FROM ceremonies WHERE expires_at < ?', [now.millisecondsSinceEpoch]);

  int pendingCount() => _db.select('SELECT COUNT(*) AS n FROM ceremonies').first['n'] as int;
}

/// Security events: sign-ins, failures, passkey changes, token reuse.
/// Never stores passwords, tokens or full request data.
class AuditLog {
  AuditLog(this._store);
  final AppDatabase _store;

  void record(String event, {String? userId, String? ip, String? detail, required DateTime at}) {
    _store.db.execute(
      'INSERT INTO audit_log (at, event, user_id, ip, detail) VALUES (?, ?, ?, ?, ?)',
      [at.millisecondsSinceEpoch, event, userId, ip, detail],
    );
  }

  List<String> eventsFor(String userId) => _store.db
      .select('SELECT event FROM audit_log WHERE user_id = ? ORDER BY id', [userId])
      .map((r) => r['event'] as String)
      .toList();
}
