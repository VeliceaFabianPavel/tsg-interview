/// An error the API reports to the client as
/// `{"error": {"code": "...", "message": "..."}}`.
///
/// [code] is stable and meant for programs; [message] is written for the
/// person using the app and never contains internal details.
class ApiError implements Exception {
  const ApiError(this.status, this.code, this.message, {this.retryAfter});

  const ApiError.badRequest(String message, {String code = 'bad_request'})
    : this(400, code, message);

  const ApiError.unauthorized([String message = 'Please sign in.', String code = 'unauthorized'])
    : this(401, code, message);

  const ApiError.forbidden([String message = 'This request is not allowed.'])
    : this(403, 'forbidden', message);

  const ApiError.notFound([String message = 'Not found.']) : this(404, 'not_found', message);

  ApiError.tooManyRequests(
    Duration retryAfter, [
    String message = 'Too many attempts. Please wait a moment and try again.',
  ]) : this(429, 'rate_limited', message, retryAfter: retryAfter);

  final int status;
  final String code;
  final String message;
  final Duration? retryAfter;

  Map<String, Object?> toJson() => {
    'error': {'code': code, 'message': message},
  };

  @override
  String toString() => 'ApiError($status, $code)';
}
