import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Byte helpers shared by the server: secure randomness, base64url and a
/// constant-time comparison.

final _random = Random.secure();

/// [length] bytes from the operating system's CSPRNG.
Uint8List randomBytes(int length) {
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = _random.nextInt(256);
  }
  return bytes;
}

/// A random, URL-safe identifier (128 bits by default).
String randomId([int bytes = 16]) => base64UrlNoPad(randomBytes(bytes));

/// Base64url without padding, as WebAuthn uses it.
String base64UrlNoPad(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

final _base64UrlAlphabet = RegExp(r'^[A-Za-z0-9_-]*$');

/// Decodes base64url with or without padding. Throws [FormatException] for
/// any character outside the URL-safe alphabet (no silent acceptance of
/// standard base64, whitespace or garbage).
Uint8List base64UrlDecodeStrict(String input) {
  final trimmed = input.endsWith('==')
      ? input.substring(0, input.length - 2)
      : input.endsWith('=')
      ? input.substring(0, input.length - 1)
      : input;
  if (!_base64UrlAlphabet.hasMatch(trimmed) || trimmed.length % 4 == 1) {
    throw const FormatException('invalid base64url');
  }
  return base64Url.decode(base64Url.normalize(trimmed));
}

/// Compares two byte sequences in time that depends only on their length,
/// so a comparison of secrets leaks nothing through timing.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Big-endian unsigned integer from bytes.
BigInt bigIntFromBytes(List<int> bytes) {
  var result = BigInt.zero;
  for (final b in bytes) {
    result = (result << 8) | BigInt.from(b);
  }
  return result;
}
