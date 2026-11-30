import 'dart:convert';
import 'dart:typed_data';

/// A minimal CBOR encoder (RFC 8949), enough to build the attestation
/// objects and COSE keys a real authenticator would send.
Uint8List cbor(Object? value) {
  final out = BytesBuilder();
  _encode(value, out);
  return out.toBytes();
}

void _encode(Object? value, BytesBuilder out) {
  switch (value) {
    case null:
      out.addByte(0xf6);
    case final bool b:
      out.addByte(b ? 0xf5 : 0xf4);
    case final int n when n >= 0:
      _head(0, n, out);
    case final int n:
      _head(1, -1 - n, out);
    case final Uint8List bytes:
      _head(2, bytes.length, out);
      out.add(bytes);
    case final String text:
      final bytes = utf8.encode(text);
      _head(3, bytes.length, out);
      out.add(bytes);
    case final List<Object?> list:
      _head(4, list.length, out);
      for (final item in list) {
        _encode(item, out);
      }
    case final Map<Object?, Object?> map:
      _head(5, map.length, out);
      for (final entry in map.entries) {
        _encode(entry.key, out);
        _encode(entry.value, out);
      }
    default:
      throw ArgumentError('cannot encode ${value.runtimeType}');
  }
}

void _head(int major, int value, BytesBuilder out) {
  final type = major << 5;
  if (value < 24) {
    out.addByte(type | value);
  } else if (value < 0x100) {
    out
      ..addByte(type | 24)
      ..addByte(value);
  } else if (value < 0x10000) {
    out
      ..addByte(type | 25)
      ..add([value >> 8, value & 0xff]);
  } else if (value < 0x100000000) {
    out
      ..addByte(type | 26)
      ..add([(value >> 24) & 0xff, (value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff]);
  } else {
    final data = ByteData(8)..setUint64(0, value);
    out
      ..addByte(type | 27)
      ..add(data.buffer.asUint8List());
  }
}
