import 'dart:math' as math;

/// A token bucket per key (usually the client IP).
///
/// Each key holds up to [capacity] tokens and regains [refillPerSecond];
/// a request spends one. When the bucket is empty the request is refused
/// and the caller learns how long to wait.
///
/// Memory is bounded: at most [maxKeys] buckets are kept, least recently
/// used first out. Losing a bucket only resets that key to a full one.
class RateLimiter {
  RateLimiter({
    required this.capacity,
    required this.refillPerSecond,
    this.maxKeys = 50000,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       assert(capacity > 0 && refillPerSecond > 0);

  /// [count] requests per [period], with a burst of [count].
  factory RateLimiter.perPeriod(int count, Duration period, {DateTime Function()? now}) =>
      RateLimiter(capacity: count.toDouble(), refillPerSecond: count / period.inSeconds, now: now);

  final double capacity;
  final double refillPerSecond;
  final int maxKeys;
  final DateTime Function() _now;

  // Map literals keep insertion order: re-inserting on use makes an LRU.
  final _buckets = <String, _Bucket>{};

  /// Spends one token of [key]. Returns `null` when allowed, otherwise the
  /// time until a token is available.
  Duration? take(String key) {
    final now = _now().microsecondsSinceEpoch / 1e6;
    final bucket = _buckets.remove(key) ?? _Bucket(capacity, now);
    bucket.tokens = math.min(capacity, bucket.tokens + (now - bucket.updated) * refillPerSecond);
    bucket.updated = now;
    _buckets[key] = bucket;
    if (_buckets.length > maxKeys) _buckets.remove(_buckets.keys.first);

    if (bucket.tokens >= 1) {
      bucket.tokens -= 1;
      return null;
    }
    final seconds = (1 - bucket.tokens) / refillPerSecond;
    return Duration(milliseconds: (seconds * 1000).ceil());
  }

  int get trackedKeys => _buckets.length;
}

class _Bucket {
  _Bucket(this.tokens, this.updated);
  double tokens;
  double updated;
}
