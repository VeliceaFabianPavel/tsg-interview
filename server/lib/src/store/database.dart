import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Opens the SQLite database and brings its schema up to date.
///
/// * `STRICT` tables: SQLite checks column types like a conventional
///   database instead of coercing values.
/// * Foreign keys with `ON DELETE CASCADE`: deleting an account deletes its
///   passkeys and sessions.
/// * `secure_delete`: deleted rows (old token hashes, removed passkeys) are
///   overwritten with zeros instead of lingering in free pages.
/// * WAL journal: readers do not block the writer.
/// * Every query uses bound parameters; no SQL is ever built from input.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  /// Opens (or creates) the database file at [path]; `:memory:` for tests.
  static AppDatabase open(String path) {
    if (path != ':memory:') {
      final file = File(path);
      file.parent.createSync(recursive: true);
    }
    final db = sqlite3.open(path);
    db
      ..execute('PRAGMA foreign_keys = ON')
      ..execute('PRAGMA secure_delete = ON')
      ..execute('PRAGMA busy_timeout = 5000');
    if (path != ':memory:') {
      db.execute('PRAGMA journal_mode = WAL');
      // Only the server's user may read the file.
      if (!Platform.isWindows) Process.runSync('chmod', ['600', path]);
    }
    final store = AppDatabase._(db);
    store._migrate();
    return store;
  }

  void close() => db.close();

  /// Runs [action] in a transaction.
  T transaction<T>(T Function() action) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  static const _migrations = <String>[
    // 1: accounts, passkeys, sessions, WebAuthn ceremonies, audit log.
    '''
    CREATE TABLE users (
      id             TEXT PRIMARY KEY,
      email          TEXT NOT NULL UNIQUE,
      display_name   TEXT NOT NULL,
      password_hash  TEXT NOT NULL,
      user_handle    BLOB NOT NULL UNIQUE,
      created_at     INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE passkeys (
      id               TEXT PRIMARY KEY,
      user_id          TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      credential_id    BLOB NOT NULL UNIQUE,
      public_key       BLOB NOT NULL,
      algorithm        INTEGER NOT NULL,
      sign_count       INTEGER NOT NULL,
      transports       TEXT NOT NULL,
      name             TEXT NOT NULL,
      backup_eligible  INTEGER NOT NULL,
      backed_up        INTEGER NOT NULL,
      created_at       INTEGER NOT NULL,
      last_used_at     INTEGER
    ) STRICT;
    CREATE INDEX passkeys_by_user ON passkeys(user_id);

    CREATE TABLE sessions (
      id                     TEXT PRIMARY KEY,
      user_id                TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      access_hash            BLOB NOT NULL UNIQUE,
      access_expires_at      INTEGER NOT NULL,
      refresh_hash           BLOB NOT NULL UNIQUE,
      previous_refresh_hash  BLOB,
      refresh_expires_at     INTEGER NOT NULL,
      absolute_expires_at    INTEGER NOT NULL,
      client                 TEXT NOT NULL,
      auth_method            TEXT NOT NULL,
      created_at             INTEGER NOT NULL,
      last_used_at           INTEGER NOT NULL,
      rotated_at             INTEGER,
      revoked_at             INTEGER
    ) STRICT;
    CREATE INDEX sessions_by_user ON sessions(user_id);
    CREATE INDEX sessions_by_previous_refresh ON sessions(previous_refresh_hash);

    CREATE TABLE ceremonies (
      id          TEXT PRIMARY KEY,
      kind        TEXT NOT NULL CHECK (kind IN ('registration', 'authentication')),
      user_id     TEXT REFERENCES users(id) ON DELETE CASCADE,
      challenge   BLOB NOT NULL,
      expires_at  INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE audit_log (
      id       INTEGER PRIMARY KEY,
      at       INTEGER NOT NULL,
      event    TEXT NOT NULL,
      user_id  TEXT,
      ip       TEXT,
      detail   TEXT
    ) STRICT;
    CREATE INDEX audit_by_user ON audit_log(user_id, at);
    ''',
  ];

  void _migrate() {
    final current = db.select('PRAGMA user_version').first.columnAt(0) as int;
    for (var version = current; version < _migrations.length; version++) {
      transaction(() {
        db
          ..execute(_migrations[version])
          ..execute('PRAGMA user_version = ${version + 1}');
      });
    }
  }
}
