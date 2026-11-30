import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_exception.dart';

/// A small JSON client on top of `package:http`.
///
/// It adds what every call needs and `http` leaves out:
///
/// * a timeout on the whole request,
/// * a cap on the size of the response, so a hostile or broken server
///   cannot exhaust memory,
/// * strict decoding: a body that is not JSON becomes a
///   [BadResponseException] instead of a crash further up,
/// * the translation of transport failures into [AppException]s.
class JsonHttpClient {
  JsonHttpClient(
    this._client, {
    this.timeout = const Duration(seconds: 15),
    this.maxResponseBytes = 8 * 1024 * 1024,
  });

  final http.Client _client;
  final Duration timeout;
  final int maxResponseBytes;

  /// GETs [uri] and returns the decoded JSON body.
  Future<Object?> getJson(Uri uri, {Map<String, String>? headers}) async {
    final response = await send('GET', uri, headers: headers);
    return response.body;
  }

  /// Sends a request with an optional JSON [body] and returns the status and
  /// the decoded body. Statuses of 400 and above throw
  /// [HttpStatusException], with the server's message when it sent one.
  Future<JsonResponse> send(
    String method,
    Uri uri, {
    Object? body,
    Map<String, String>? headers,
  }) async {
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    if (headers != null) request.headers.addAll(headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.StreamedResponse streamed;
    final List<int> bytes;
    try {
      streamed = await _client.send(request).timeout(timeout);
      final declared = streamed.contentLength;
      if (declared != null && declared > maxResponseBytes) {
        throw const BadResponseException('The answer is too large.');
      }
      bytes = await _readCapped(streamed.stream).timeout(timeout);
    } on AppException {
      rethrow;
    } on TimeoutException {
      throw const NetworkException('The server took too long to answer.');
    } on http.ClientException {
      throw const NetworkException();
    } on Exception {
      // SocketException, HandshakeException and their web counterparts.
      throw const NetworkException();
    }

    final decoded = _decode(bytes, streamed.headers['content-type']);
    final status = streamed.statusCode;
    if (status >= 400) {
      throw _statusError(status, decoded);
    }
    if (status >= 300) {
      // Redirects are not followed: an API never needs one, and following
      // them could send credentials to another host.
      throw const BadResponseException('The server redirected the request.');
    }
    if (decoded is _NotJson) throw const BadResponseException();
    return JsonResponse(status, decoded, streamed.headers);
  }

  Future<List<int>> _readCapped(Stream<List<int>> stream) async {
    final buffer = <int>[];
    await for (final chunk in stream) {
      buffer.addAll(chunk);
      if (buffer.length > maxResponseBytes) {
        throw const BadResponseException('The answer is too large.');
      }
    }
    return buffer;
  }

  Object? _decode(List<int> bytes, String? contentType) {
    if (bytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return _NotJson(contentType);
    }
  }

  HttpStatusException _statusError(int status, Object? body) {
    String? code;
    String? message;
    if (body is Map<String, dynamic>) {
      final error = body['error'];
      if (error is Map<String, dynamic>) {
        code = error['code'] is String ? error['code'] as String : null;
        message = error['message'] is String ? error['message'] as String : null;
      }
    }
    return HttpStatusException(status, message ?? _defaultMessage(status), code: code);
  }

  static String _defaultMessage(int status) => switch (status) {
    401 => 'Your session has ended. Please sign in again.',
    403 => 'You are not allowed to do this.',
    404 => 'This item no longer exists.',
    429 => 'Too many attempts. Wait a moment and try again.',
    >= 500 => 'The server had a problem. Please try again later.',
    _ => 'The request could not be completed.',
  };
}

/// A decoded response: the status, the JSON body and the headers.
class JsonResponse {
  const JsonResponse(this.statusCode, this.body, this.headers);

  final int statusCode;
  final Object? body;
  final Map<String, String> headers;

  /// The body as a JSON object, or a [BadResponseException].
  Map<String, dynamic> get object {
    final value = body;
    if (value is Map<String, dynamic>) return value;
    throw const BadResponseException();
  }
}

/// Marker for a body that could not be decoded as JSON.
class _NotJson {
  const _NotJson(this.contentType);
  final String? contentType;
}
