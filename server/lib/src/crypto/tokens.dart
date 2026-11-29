import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';

/// Opaque bearer tokens.
///
/// A token is 256 random bits, base64url-encoded, behind a recognisable
/// prefix (`dsp_at_` for access tokens, `dsp_rt_` for refresh tokens). The
/// prefix lets secret scanners spot a leaked token in a log or a
/// repository.
///
/// The database only ever stores the SHA-256 of a token. A copy of the
/// database is therefore useless for impersonating anyone, and since the
/// tokens are long and random, a plain (unsalted) hash is enough: there is
/// nothing to brute-force.
abstract final class Tokens {
  static const accessPrefix = 'dsp_at_';
  static const refreshPrefix = 'dsp_rt_';

  static String newAccessToken() => '$accessPrefix${base64UrlNoPad(randomBytes(32))}';

  static String newRefreshToken() => '$refreshPrefix${base64UrlNoPad(randomBytes(32))}';

  /// The value stored in the database for [token].
  static Uint8List hash(String token) =>
      Uint8List.fromList(sha256.convert(utf8.encode(token)).bytes);

  static final _shape = RegExp(r'^dsp_(at|rt)_[A-Za-z0-9_-]{43}$');

  /// Whether [token] has the shape of one of our tokens. Checked before any
  /// database lookup, so garbage never reaches SQL.
  static bool looksValid(String token, {required bool refresh}) {
    final m = _shape.firstMatch(token);
    return m != null && m.group(1) == (refresh ? 'rt' : 'at');
  }
}
