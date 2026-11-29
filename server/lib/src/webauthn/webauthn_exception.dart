/// A WebAuthn response failed verification.
///
/// The [reason] is written to the server log for diagnosis; the client only
/// ever receives a generic message, so an attacker learns nothing about
/// which check failed.
class WebAuthnException implements Exception {
  WebAuthnException(this.reason);

  final String reason;

  @override
  String toString() => 'WebAuthnException: $reason';
}
