import '../crypto/bytes.dart';
import '../crypto/tokens.dart';
import '../http/api_error.dart';
import '../store/database.dart';
import '../store/records.dart';
import '../store/repositories.dart';

/// The kind of client a session belongs to. It decides how the refresh
/// token travels: in the JSON body for native apps (which keep it in the
/// OS keystore), in an HttpOnly cookie for the browser (where script must
/// never see it).
enum ClientKind {
  web,
  native;

  static ClientKind parse(String? header) => header == 'web' ? web : native;
}

/// A freshly issued pair of tokens. The plain tokens exist only here, on
/// their way to the client; the database keeps their hashes.
class IssuedSession {
  IssuedSession({
    required this.sessionId,
    required this.accessToken,
    required this.accessExpiresIn,
    required this.refreshToken,
    required this.refreshExpiresAt,
  });

  final String sessionId;
  final String accessToken;
  final Duration accessExpiresIn;
  final String refreshToken;
  final DateTime refreshExpiresAt;
}

/// An authenticated request: the session and its owner.
class Authenticated {
  Authenticated(this.session, this.user);
  final SessionRecord session;
  final UserRecord user;
}

/// Issues, checks, rotates and revokes sessions.
///
/// * **Access tokens** live 15 minutes, so a leaked one is short-lived.
/// * **Refresh tokens** are single-use. Each refresh returns a new pair and
///   invalidates the old refresh token ("rotation").
/// * **Reuse detection**: presenting a refresh token that was already
///   rotated means two parties hold it, one of them not legitimately. The
///   whole session is revoked, ending both. (A short grace period absorbs
///   the harmless case of two browser tabs refreshing at the same moment.)
/// * **Lifetime**: a session stays alive while it is used at least every
///   30 days, and ends after 90 days whatever happens.
class SessionService {
  SessionService(this._db, {required this._now, this.policy = const SessionPolicy()})
    : _sessions = SessionRepository(_db),
      _users = UserRepository(_db),
      _audit = AuditLog(_db);

  final AppDatabase _db;
  final DateTime Function() _now;
  final SessionPolicy policy;
  final SessionRepository _sessions;
  final UserRepository _users;
  final AuditLog _audit;

  IssuedSession issue({
    required String userId,
    required ClientKind client,
    required String authMethod,
  }) {
    final now = _now();
    final access = Tokens.newAccessToken();
    final refresh = Tokens.newRefreshToken();
    final absolute = now.add(policy.absoluteLifetime);
    final refreshExpires = _earliest(now.add(policy.idleLifetime), absolute);
    final id = randomId();
    _sessions.insert(
      id: id,
      userId: userId,
      accessHash: Tokens.hash(access),
      accessExpiresAt: now.add(policy.accessLifetime),
      refreshHash: Tokens.hash(refresh),
      refreshExpiresAt: refreshExpires,
      absoluteExpiresAt: absolute,
      client: client.name,
      authMethod: authMethod,
      now: now,
    );
    return IssuedSession(
      sessionId: id,
      accessToken: access,
      accessExpiresIn: policy.accessLifetime,
      refreshToken: refresh,
      refreshExpiresAt: refreshExpires,
    );
  }

  /// Resolves `Authorization: Bearer <token>`. Throws 401 for a missing,
  /// malformed, unknown, expired or revoked token, without saying which.
  Authenticated authenticate(String? authorization) {
    const prefix = 'Bearer ';
    if (authorization == null || !authorization.startsWith(prefix)) {
      throw const ApiError.unauthorized();
    }
    final token = authorization.substring(prefix.length).trim();
    if (!Tokens.looksValid(token, refresh: false)) throw const ApiError.unauthorized();
    final session = _sessions.byAccessHash(Tokens.hash(token));
    final now = _now();
    if (session == null || session.revokedAt != null || !now.isBefore(session.accessExpiresAt)) {
      throw const ApiError.unauthorized();
    }
    final user = _users.byId(session.userId);
    if (user == null) throw const ApiError.unauthorized();
    return Authenticated(session, user);
  }

  /// Exchanges [refreshToken] for a new pair (rotation). The session keeps
  /// its id, client kind and absolute expiry.
  ({IssuedSession issued, UserRecord user}) refresh(
    String? refreshToken, {
    required ClientKind client,
    String? ip,
  }) {
    const ended = ApiError.unauthorized(
      'Your session has ended. Please sign in again.',
      'session_ended',
    );
    if (refreshToken == null || !Tokens.looksValid(refreshToken, refresh: true)) throw ended;
    final hash = Tokens.hash(refreshToken);
    final now = _now();

    // The transaction returns the outcome instead of throwing, so that a
    // revocation decided inside it is committed, not rolled back.
    final outcome = _db.transaction<Object>(() {
      final session = _sessions.byRefreshHash(hash);
      if (session == null) {
        final replayed = _sessions.byPreviousRefreshHash(hash);
        if (replayed != null && replayed.revokedAt == null) {
          final rotatedAt = replayed.rotatedAt;
          if (replayed.client == ClientKind.web.name &&
              rotatedAt != null &&
              now.difference(rotatedAt) <= policy.concurrentRefreshGrace) {
            // Two tabs sharing one cookie refreshed at once; the browser
            // already has the newer cookie. Not an attack.
            return const ApiError(
              401,
              'refresh_superseded',
              'The session was renewed in another tab.',
            );
          }
          _sessions.revoke(replayed.id, now);
          _audit.record(
            'refresh_token_reuse',
            userId: replayed.userId,
            ip: ip,
            detail: 'session revoked',
            at: now,
          );
        }
        return ended;
      }
      if (session.revokedAt != null ||
          !now.isBefore(session.refreshExpiresAt) ||
          !now.isBefore(session.absoluteExpiresAt) ||
          session.client != client.name) {
        return ended;
      }
      final user = _users.byId(session.userId);
      if (user == null) return ended;

      final access = Tokens.newAccessToken();
      final refresh = Tokens.newRefreshToken();
      final refreshExpires = _earliest(now.add(policy.idleLifetime), session.absoluteExpiresAt);
      _sessions.rotate(
        id: session.id,
        oldRefreshHash: hash,
        accessHash: Tokens.hash(access),
        accessExpiresAt: _earliest(now.add(policy.accessLifetime), session.absoluteExpiresAt),
        refreshHash: Tokens.hash(refresh),
        refreshExpiresAt: refreshExpires,
        now: now,
      );
      return (
        issued: IssuedSession(
          sessionId: session.id,
          accessToken: access,
          accessExpiresIn: policy.accessLifetime,
          refreshToken: refresh,
          refreshExpiresAt: refreshExpires,
        ),
        user: user,
      );
    });
    if (outcome is ApiError) throw outcome;
    return outcome as ({IssuedSession issued, UserRecord user});
  }

  void revoke(String sessionId) => _sessions.revoke(sessionId, _now());

  int revokeAll(String userId) => _sessions.revokeAllForUser(userId, _now());

  void purge() => _sessions.purge(_now());

  static DateTime _earliest(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
}

class SessionPolicy {
  const SessionPolicy({
    this.accessLifetime = const Duration(minutes: 15),
    this.idleLifetime = const Duration(days: 30),
    this.absoluteLifetime = const Duration(days: 90),
    this.concurrentRefreshGrace = const Duration(seconds: 20),
  });

  final Duration accessLifetime;
  final Duration idleLifetime;
  final Duration absoluteLifetime;
  final Duration concurrentRefreshGrace;
}
