import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../crypto/bytes.dart';
import 'webauthn_exception.dart';

/// A credential public key in COSE format (RFC 9052/9053), able to verify
/// assertion signatures.
///
/// Two algorithms are accepted, which together cover every mainstream
/// passkey provider:
///
/// * ES256 (COSE -7): ECDSA on P-256 with SHA-256 (Apple, Google,
///   Microsoft, 1Password, security keys ...);
/// * RS256 (COSE -257): RSASSA-PKCS1-v1_5 with SHA-256 (older Windows
///   Hello), with a modulus of at least 2048 bits.
sealed class CoseKey {
  const CoseKey();

  static const es256 = -7;
  static const rs256 = -257;

  /// The algorithms offered to authenticators, in order of preference.
  static const supportedAlgorithms = [es256, rs256];

  int get algorithm;

  /// Parses a decoded COSE key map. Throws [WebAuthnException] for keys
  /// that are malformed, use another algorithm or are too weak.
  static CoseKey parse(Map<Object?, Object?> map) {
    final kty = map[1];
    final alg = map[3];
    if (kty == 2 && alg == es256) return Es256Key._parse(map);
    if (kty == 3 && alg == rs256) return Rs256Key._parse(map);
    throw WebAuthnException('unsupported key type $kty / algorithm $alg');
  }

  /// Verifies [signature] over [data].
  bool verify(Uint8List data, Uint8List signature);
}

/// ECDSA P-256 / SHA-256.
final class Es256Key extends CoseKey {
  Es256Key._(this._key);

  final ECPublicKey _key;

  static final _curve = ECCurve_secp256r1();

  @override
  int get algorithm => CoseKey.es256;

  static Es256Key _parse(Map<Object?, Object?> map) {
    final crv = map[-1];
    final x = map[-2];
    final y = map[-3];
    if (crv != 1) throw WebAuthnException('EC key is not on P-256');
    if (x is! Uint8List || y is! Uint8List || x.length != 32 || y.length != 32) {
      throw WebAuthnException('bad EC coordinates');
    }
    final xi = bigIntFromBytes(x);
    final yi = bigIntFromBytes(y);
    if (xi >= _p || yi >= _p) throw WebAuthnException('EC coordinate out of range');
    // The point must lie on the curve: y² = x³ − 3x + b (mod p). Rejecting
    // off-curve points rules out invalid-curve attacks.
    final lhs = (yi * yi) % _p;
    final rhs = (xi * xi * xi - BigInt.from(3) * xi + _b) % _p;
    if (lhs != rhs) throw WebAuthnException('EC point is not on the curve');
    final point = _curve.curve.createPoint(xi, yi);
    return Es256Key._(ECPublicKey(point, _curve));
  }

  /// The field prime and the b coefficient of P-256 (FIPS 186-4, D.1.2.3).
  static final _p = BigInt.parse(
    'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
    radix: 16,
  );
  static final _b = BigInt.parse(
    '5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b',
    radix: 16,
  );

  @override
  bool verify(Uint8List data, Uint8List signature) {
    final rs = _parseDerSignature(signature);
    if (rs == null) return false;
    final n = _curve.n;
    if (rs.r <= BigInt.zero || rs.r >= n || rs.s <= BigInt.zero || rs.s >= n) return false;
    final signer = ECDSASigner(SHA256Digest())..init(false, PublicKeyParameter<ECPublicKey>(_key));
    try {
      return signer.verifySignature(data, ECSignature(rs.r, rs.s));
    } on Object {
      return false;
    }
  }

  /// WebAuthn ES256 signatures are DER: SEQUENCE { INTEGER r, INTEGER s }.
  /// Parsed strictly: exact lengths, no trailing bytes.
  static ({BigInt r, BigInt s})? _parseDerSignature(Uint8List der) {
    var i = 0;
    int? readByte() => i < der.length ? der[i++] : null;
    if (readByte() != 0x30) return null;
    final seqLength = readByte();
    if (seqLength == null || seqLength != der.length - 2) return null;
    BigInt? readInt() {
      if (readByte() != 0x02) return null;
      final len = readByte();
      if (len == null || len == 0 || len > 33 || i + len > der.length) return null;
      final value = der.sublist(i, i + len);
      i += len;
      if (value[0] & 0x80 != 0) return null; // negative
      if (len > 1 && value[0] == 0 && value[1] & 0x80 == 0) return null; // non-minimal
      return bigIntFromBytes(value);
    }

    final r = readInt();
    final s = readInt();
    if (r == null || s == null || i != der.length) return null;
    return (r: r, s: s);
  }
}

/// RSASSA-PKCS1-v1_5 / SHA-256.
final class Rs256Key extends CoseKey {
  Rs256Key._(this._key);

  final RSAPublicKey _key;

  @override
  int get algorithm => CoseKey.rs256;

  static Rs256Key _parse(Map<Object?, Object?> map) {
    final n = map[-1];
    final e = map[-2];
    if (n is! Uint8List || e is! Uint8List || e.isEmpty || e.length > 8) {
      throw WebAuthnException('bad RSA key');
    }
    final modulus = bigIntFromBytes(n);
    final exponent = bigIntFromBytes(e);
    if (modulus.bitLength < 2048) throw WebAuthnException('RSA key shorter than 2048 bits');
    if (exponent < BigInt.from(3) || exponent.isEven) throw WebAuthnException('bad RSA exponent');
    return Rs256Key._(RSAPublicKey(modulus, exponent));
  }

  @override
  bool verify(Uint8List data, Uint8List signature) {
    final signer = RSASigner(SHA256Digest(), '0609608648016503040201')
      ..init(false, PublicKeyParameter<RSAPublicKey>(_key));
    try {
      return signer.verifySignature(data, RSASignature(signature));
    } on Object {
      return false;
    }
  }
}
