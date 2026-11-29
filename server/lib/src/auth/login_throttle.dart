import 'dart:math' as math;

/// Slows down password guessing against one account.
///
/// After [freeAttempts] failures for an email address, each further failure
/// locks that address for a growing time: 30 s, 1 min, 2 min ... up to
/// [maxLock]. A success, or [forgetAfter] without failures, starts over.
///
/// It applies to every email address, registered or not, so the lock
/// itself says nothing about whether an account exists. Combined with the
/// per-IP limit, a guesser gets a handful of tries per account per hour.
/// The lock is temporary on purpose: a permanent one would let anyone lock
/// someone else out.
class LoginThrottle {
  LoginThrottle({
    required this._now,
    this.freeAttempts = 5,
    this.firstLock = const Duration(seconds: 30),
    this.maxLock = const Duration(minutes: 15),
    this.forgetAfter = const Duration(hours: 1),
    this.maxTracked = 100000,
  });

  final DateTime Function() _now;
  final int freeAttempts;
  final Duration firstLock;
  final Duration maxLock;
  final Duration forgetAfter;
  final int maxTracked;

  // Map literals keep insertion order, so re-inserting on use makes an LRU.
  final _entries = <String, _Entry>{};

  /// How long [email] remains locked, or `null` when it may try now.
  Duration? lockedFor(String email) {
    final entry = _fresh(email);
    final until = entry?.lockedUntil;
    if (until == null) return null;
    final left = until.difference(_now());
    return left > Duration.zero ? left : null;
  }

  void recordFailure(String email) {
    final now = _now();
    final entry = _fresh(email) ?? _Entry();
    entry
      ..failures += 1
      ..lastFailure = now;
    final over = entry.failures - freeAttempts;
    if (over > 0) {
      final factor = math.pow(2, math.min(over - 1, 20)).toInt();
      final lock = firstLock * factor;
      entry.lockedUntil = now.add(lock > maxLock ? maxLock : lock);
    }
    _entries
      ..remove(email)
      ..[email] = entry;
    if (_entries.length > maxTracked) _entries.remove(_entries.keys.first);
  }

  void recordSuccess(String email) => _entries.remove(email);

  _Entry? _fresh(String email) {
    final entry = _entries[email];
    if (entry == null) return null;
    if (_now().difference(entry.lastFailure) > forgetAfter) {
      _entries.remove(email);
      return null;
    }
    return entry;
  }
}

class _Entry {
  int failures = 0;
  DateTime lastFailure = DateTime.utc(1970);
  DateTime? lockedUntil;
}
