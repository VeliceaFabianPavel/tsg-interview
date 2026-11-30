/// Failures that can reach the user interface.
///
/// Every layer translates its own errors (socket errors, format errors,
/// platform exceptions) into one of these, so screens only have to know a
/// small, closed set of cases and can always show a meaningful message.
sealed class AppException implements Exception {
  const AppException(this.message);

  /// A sentence that can be shown to the user as it is.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The device is offline, the host could not be reached or did not answer
/// in time.
final class NetworkException extends AppException {
  const NetworkException([
    super.message = 'The server could not be reached. Check your connection and try again.',
  ]);
}

/// The server answered with an error status.
final class HttpStatusException extends AppException {
  const HttpStatusException(this.statusCode, super.message, {this.code});

  final int statusCode;

  /// The machine-readable error code from the Dispatch API, when present
  /// (for example `invalid_credentials`).
  final String? code;

  bool get isUnauthorized => statusCode == 401;
  bool get isRateLimited => statusCode == 429;
}

/// The server answered, but not with what the app expects.
final class BadResponseException extends AppException {
  const BadResponseException([super.message = 'The server sent an answer the app cannot read.']);
}

/// The user stopped an operation (closed the passkey prompt, for example).
/// Screens usually stay silent for this one.
final class CancelledException extends AppException {
  const CancelledException([super.message = 'Cancelled.']);
}

/// Anything else, with a message that is safe to show.
final class UnexpectedException extends AppException {
  const UnexpectedException([super.message = 'Something went wrong. Please try again.']);
}

/// Returns a user-facing message for any error, without leaking internals.
String describeError(Object error) =>
    error is AppException ? error.message : const UnexpectedException().message;
