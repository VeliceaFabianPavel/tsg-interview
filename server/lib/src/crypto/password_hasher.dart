import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'bytes.dart';

/// Cost parameters of Argon2id.
class Argon2Cost {
  const Argon2Cost({required this.memoryKiB, required this.iterations, required this.parallelism});

  /// OWASP's recommended minimum for Argon2id (Password Storage Cheat Sheet):
  /// 19 MiB of memory, 2 passes, 1 lane.
  static const owasp = Argon2Cost(memoryKiB: 19456, iterations: 2, parallelism: 1);

  /// Cheap parameters for tests only.
  static const testing = Argon2Cost(memoryKiB: 64, iterations: 1, parallelism: 1);

  final int memoryKiB;
  final int iterations;
  final int parallelism;

  @override
  bool operator ==(Object other) =>
      other is Argon2Cost &&
      other.memoryKiB == memoryKiB &&
      other.iterations == iterations &&
      other.parallelism == parallelism;

  @override
  int get hashCode => Object.hash(memoryKiB, iterations, parallelism);
}

/// Hashes and verifies passwords with Argon2id, the winner of the Password
/// Hashing Competition and the first choice of OWASP.
///
/// * Hashes are stored in the standard PHC string format
///   (`$argon2id$v=19$m=19456,t=2,p=1$<salt>$<hash>`), so the parameters
///   travel with each hash and can be raised later: [needsRehash] tells
///   when a stored hash is weaker than the current policy.
/// * Each password gets a fresh 16-byte random salt.
/// * Hashing runs in a separate isolate, so a burst of sign-ins cannot
///   block the server, and at most [maxConcurrent] hashes run at once,
///   so it cannot exhaust memory either.
/// * Verification compares in constant time.
class PasswordHasher {
  PasswordHasher({this.cost = Argon2Cost.owasp, int? maxConcurrent})
    : maxConcurrent = maxConcurrent ?? Platform.numberOfProcessors.clamp(1, 8);

  final Argon2Cost cost;
  final int maxConcurrent;

  var _running = 0;
  final _waiting = <Completer<void>>[];

  static const _saltLength = 16;
  static const _hashLength = 32;

  /// Hashes [password] into a PHC string.
  Future<String> hash(String password) async {
    final salt = randomBytes(_saltLength);
    final digest = await _derive(password, salt, cost, _hashLength);
    return '\$argon2id\$v=19\$m=${cost.memoryKiB},t=${cost.iterations},p=${cost.parallelism}'
        '\$${base64NoPad(salt)}\$${base64NoPad(digest)}';
  }

  /// Checks [password] against a PHC string produced by [hash].
  /// Returns `false` (never throws) for a malformed hash.
  Future<bool> verify(String password, String encoded) async {
    final parsed = _Phc.tryParse(encoded);
    if (parsed == null) return false;
    final digest = await _derive(password, parsed.salt, parsed.cost, parsed.hash.length);
    return constantTimeEquals(digest, parsed.hash);
  }

  /// Whether [encoded] was made with weaker parameters than [cost].
  bool needsRehash(String encoded) {
    final parsed = _Phc.tryParse(encoded);
    if (parsed == null) return true;
    final c = parsed.cost;
    return c.memoryKiB < cost.memoryKiB || c.iterations < cost.iterations;
  }

  Future<Uint8List> _derive(String password, Uint8List salt, Argon2Cost cost, int length) async {
    await _acquire();
    try {
      final passwordBytes = Uint8List.fromList(utf8.encode(password));
      return await Isolate.run(() => argon2id(passwordBytes, salt, cost, length));
    } finally {
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_running < maxConcurrent) {
      _running++;
      return;
    }
    final waiter = Completer<void>();
    _waiting.add(waiter);
    await waiter.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _running--;
    }
  }

  static String base64NoPad(List<int> bytes) => base64.encode(bytes).replaceAll('=', '');
}

/// Raw Argon2id (version 0x13) through PointyCastle.
Uint8List argon2id(Uint8List password, Uint8List salt, Argon2Cost cost, int length) {
  final generator = Argon2BytesGenerator()
    ..init(
      Argon2Parameters(
        Argon2Parameters.ARGON2_id,
        salt,
        desiredKeyLength: length,
        iterations: cost.iterations,
        memory: cost.memoryKiB,
        lanes: cost.parallelism,
        version: Argon2Parameters.ARGON2_VERSION_13,
      ),
    );
  return generator.process(password);
}

class _Phc {
  _Phc(this.cost, this.salt, this.hash);

  final Argon2Cost cost;
  final Uint8List salt;
  final Uint8List hash;

  static final _pattern = RegExp(
    r'^\$argon2id\$v=19\$m=(\d{1,7}),t=(\d{1,3}),p=(\d{1,2})\$([A-Za-z0-9+/]{16,64})\$([A-Za-z0-9+/]{16,128})$',
  );

  static _Phc? tryParse(String encoded) {
    final m = _pattern.firstMatch(encoded);
    if (m == null) return null;
    try {
      final cost = Argon2Cost(
        memoryKiB: int.parse(m.group(1)!),
        iterations: int.parse(m.group(2)!),
        parallelism: int.parse(m.group(3)!),
      );
      // Refuse absurd parameters that would turn verification into a DoS.
      if (cost.memoryKiB > 1 << 20 || cost.iterations > 10 || cost.parallelism > 16) return null;
      return _Phc(
        cost,
        base64.decode(base64.normalize(m.group(4)!)),
        base64.decode(base64.normalize(m.group(5)!)),
      );
    } on FormatException {
      return null;
    }
  }
}
