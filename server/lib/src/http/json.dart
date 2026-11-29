import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';

import 'api_error.dart';

/// The largest request body the API reads. Every legitimate request,
/// passkey responses included, is a few kilobytes.
const maxRequestBytes = 64 * 1024;

/// Reads the request body as a JSON object.
///
/// Refuses (400/413/415) anything that is not `application/json`, larger
/// than [maxRequestBytes], not UTF-8, or not an object. Reading stops as
/// soon as the limit is passed, so a huge body costs nothing.
Future<Map<String, dynamic>> readJsonObject(Request request) async {
  final type = request.headers['content-type']?.toLowerCase() ?? '';
  if (!type.startsWith('application/json')) {
    throw const ApiError(415, 'unsupported_media_type', 'Requests must be sent as JSON.');
  }
  final declared = request.contentLength;
  if (declared != null && declared > maxRequestBytes) throw _tooLarge;

  final bytes = <int>[];
  await for (final chunk in request.read()) {
    bytes.addAll(chunk);
    if (bytes.length > maxRequestBytes) throw _tooLarge;
  }
  if (bytes.isEmpty) return <String, dynamic>{};
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const ApiError.badRequest('The request is not valid JSON.');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const ApiError.badRequest('The request must be a JSON object.');
  }
  return decoded;
}

const _tooLarge = ApiError(413, 'too_large', 'The request is too large.');

/// A JSON response. API responses are never cached anywhere.
Response jsonResponse(Object? body, {int status = 200, Map<String, Object>? headers}) => Response(
  status,
  body: jsonEncode(body),
  headers: {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    ...?headers,
  },
);

/// Reads a string field: present, a string, trimmed, within [maxLength].
String requireString(
  Map<String, dynamic> json,
  String field, {
  int maxLength = 1024,
  bool trim = true,
}) {
  final value = json[field];
  if (value is! String) throw ApiError.badRequest('"$field" is required.', code: 'invalid_$field');
  final result = trim ? value.trim() : value;
  if (result.isEmpty) throw ApiError.badRequest('"$field" is required.', code: 'invalid_$field');
  if (result.length > maxLength) {
    throw ApiError.badRequest('"$field" is too long.', code: 'invalid_$field');
  }
  return result;
}
