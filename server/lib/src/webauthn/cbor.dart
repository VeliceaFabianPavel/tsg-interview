import 'dart:convert';
import 'dart:typed_data';

/// Thrown for CBOR the decoder refuses.
class CborException implements Exception {
  CborException(this.message);
  final String message;
  @override
  String toString() => 'CborException: $message';
}

/// A strict, minimal CBOR decoder (RFC 8949) for WebAuthn.
///
/// WebAuthn only needs a small part of CBOR: the attestation object and the
/// COSE public key are maps of integers, text and byte strings. This
/// decoder accepts exactly that and refuses everything else (tags, floats,
/// indefinite lengths, duplicate map keys, nesting deeper than [maxDepth]).
/// A small decoder written for the purpose is easier to audit than a
/// general-purpose library, and everything it does not understand is an
/// error rather than a guess.
///
/// Values decode to `int`, `Uint8List`, `String`, `bool`, `null`, `List`
/// and `Map<Object?, Object?>`.
class CborDecoder {
  CborDecoder(this._bytes, [this._offset = 0]);

  static const maxDepth = 16;
  static const maxItems = 4096;

  final Uint8List _bytes;
  int _offset;

  /// Position after the last decoded item.
  int get offset => _offset;

  /// Decodes a single item that must span all of [bytes].
  static Object? decodeAll(Uint8List bytes) {
    final decoder = CborDecoder(bytes);
    final value = decoder.next();
    if (decoder.offset != bytes.length) {
      throw CborException('trailing bytes');
    }
    return value;
  }

  /// Decodes the next item.
  Object? next() => _item(0);

  Object? _item(int depth) {
    if (depth > maxDepth) throw CborException('nesting too deep');
    final initial = _byte();
    final major = initial >> 5;
    final info = initial & 0x1f;
    switch (major) {
      case 0:
        return _argument(info);
      case 1:
        return -1 - _argument(info);
      case 2:
        return _take(_length(info));
      case 3:
        try {
          return utf8.decode(_take(_length(info)));
        } on FormatException {
          throw CborException('invalid UTF-8 in text string');
        }
      case 4:
        final length = _length(info);
        return List<Object?>.unmodifiable([for (var i = 0; i < length; i++) _item(depth + 1)]);
      case 5:
        final length = _length(info);
        final map = <Object?, Object?>{};
        for (var i = 0; i < length; i++) {
          final key = _item(depth + 1);
          if (key is! int && key is! String) throw CborException('unsupported map key');
          if (map.containsKey(key)) throw CborException('duplicate map key');
          map[key] = _item(depth + 1);
        }
        return Map<Object?, Object?>.unmodifiable(map);
      case 7:
        return switch (info) {
          20 => false,
          21 => true,
          22 => null,
          _ => throw CborException('unsupported simple value or float'),
        };
      default:
        throw CborException('tags are not supported');
    }
  }

  int _byte() {
    if (_offset >= _bytes.length) throw CborException('unexpected end of data');
    return _bytes[_offset++];
  }

  Uint8List _take(int length) {
    if (length < 0 || _offset + length > _bytes.length) {
      throw CborException('length exceeds data');
    }
    final out = Uint8List.sublistView(_bytes, _offset, _offset + length);
    _offset += length;
    return Uint8List.fromList(out);
  }

  int _length(int info) {
    final length = _argument(info);
    if (length > maxItems && length > _bytes.length) {
      throw CborException('length too large');
    }
    return length;
  }

  int _argument(int info) {
    if (info < 24) return info;
    final size = switch (info) {
      24 => 1,
      25 => 2,
      26 => 4,
      27 => 8,
      _ => throw CborException('indefinite or reserved length'),
    };
    var value = 0;
    for (var i = 0; i < size; i++) {
      value = (value << 8) | _byte();
    }
    // Values that do not fit a signed 64-bit int (or are negative after
    // the shift) are never needed by WebAuthn.
    if (value < 0) throw CborException('integer too large');
    return value;
  }
}
