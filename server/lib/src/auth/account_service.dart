import 'package:sqlite3/sqlite3.dart';

import '../crypto/bytes.dart';
import '../crypto/password_hasher.dart';
import '../http/api_error.dart';
import '../store/database.dart';
import '../store/records.dart';
import '../store/repositories.dart';
import 'credential_rules.dart';
import 'login_throttle.dart';

/// Creating accounts and signing in with a password.
class AccountService {
  AccountService(this._db, {required this._hasher, required this._throttle, required this._now})
    : _users = UserRepository(_db),
      _audit = AuditLog(_db);

  final AppDatabase _db;
  final PasswordHasher _hasher;
  final LoginThrottle _throttle;
  final DateTime Function() _now;
  final UserRepository _users;
  final AuditLog _audit;

  /// A real Argon2id hash of a random password. Signing in with an unknown
  /// email still verifies a password against it, so the response takes
  /// the same time whether or not the account exists.
  late final Future<String> _dummyHash = _hasher.hash(randomId(24));

  static const invalidCredentials = ApiError.unauthorized(
    'The email address or password is not correct.',
    'invalid_credentials',
  );

  Future<UserRecord> register({
    required Object? email,
    required Object? password,
    required Object? displayName,
    String? ip,
  }) async {
    final normalized = CredentialRules.normalizeEmail(email);
    final name = CredentialRules.displayName(displayName);
    CredentialRules.newPassword(password, email: normalized);

    if (_users.byEmail(normalized) != null) throw _emailUnavailable;
    // Stored with millisecond precision; keep the response identical.
    final created = DateTime.fromMillisecondsSinceEpoch(_now().millisecondsSinceEpoch, isUtc: true);
    final user = UserRecord(
      id: randomId(),
      email: normalized,
      displayName: name,
      passwordHash: await _hasher.hash(password! as String),
      userHandle: randomBytes(32),
      createdAt: created,
    );
    try {
      _db.transaction(() {
        _users.insert(user);
        _audit.record('account_created', userId: user.id, ip: ip, at: user.createdAt);
      });
    } on SqliteException catch (e) {
      // Two registrations for the same address at the same moment.
      if (e.extendedResultCode == 2067 /* SQLITE_CONSTRAINT_UNIQUE */ ) throw _emailUnavailable;
      rethrow;
    }
    return user;
  }

  static const _emailUnavailable = ApiError(
    409,
    'email_unavailable',
    'This email address cannot be used. If it is yours, sign in instead.',
  );

  /// Checks an email and password. Every failure looks the same to the
  /// caller (same message, same timing); the throttle slows guessing.
  Future<UserRecord> signIn({required Object? email, required Object? password, String? ip}) async {
    if (email is! String || password is! String || password.isEmpty || password.length > 1024) {
      throw invalidCredentials;
    }
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || normalized.length > CredentialRules.maxEmailLength) {
      throw invalidCredentials;
    }

    final locked = _throttle.lockedFor(normalized);
    if (locked != null) {
      throw ApiError.tooManyRequests(
        locked,
        'Too many unsuccessful attempts. Try again in ${_humanize(locked)}, or sign in with a passkey.',
      );
    }

    final user = _users.byEmail(normalized);
    final ok = await _hasher.verify(password, user?.passwordHash ?? await _dummyHash);
    if (user == null || !ok) {
      _throttle.recordFailure(normalized);
      _audit.record('sign_in_failed', userId: user?.id, ip: ip, detail: 'password', at: _now());
      throw invalidCredentials;
    }
    _throttle.recordSuccess(normalized);

    // Hashes made under an older, cheaper policy are upgraded on the fly.
    if (_hasher.needsRehash(user.passwordHash)) {
      _users.updatePasswordHash(user.id, await _hasher.hash(password));
    }
    _audit.record('sign_in', userId: user.id, ip: ip, detail: 'password', at: _now());
    return user;
  }

  /// Warms up the dummy hash at start-up, off the request path.
  Future<void> warmUp() => _dummyHash;

  static String _humanize(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds.clamp(1, 59)} seconds';
    final minutes = (d.inSeconds / 60).ceil();
    return minutes == 1 ? '1 minute' : '$minutes minutes';
  }
}
