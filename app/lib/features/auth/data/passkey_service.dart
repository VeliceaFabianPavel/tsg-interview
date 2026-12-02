import 'package:flutter/foundation.dart';
import 'package:passkeys/authenticator.dart';
import 'package:passkeys/types.dart';

import '../../../core/network/app_exception.dart';

/// Talks to the platform authenticator (Face ID, fingerprint, Windows
/// Hello, a security key, a phone over Bluetooth ...).
///
/// It is a thin translator: the server's WebAuthn options go in as JSON,
/// the signed response comes out as JSON, and the platform's many
/// exceptions become a few [AppException]s with messages a person can act
/// on. All verification happens on the server.
class PasskeyService {
  PasskeyService([PasskeyAuthenticator? authenticator])
    : _authenticator = authenticator ?? PasskeyAuthenticator();

  final PasskeyAuthenticator _authenticator;

  /// Creates a passkey from `PublicKeyCredentialCreationOptionsJSON` and
  /// returns the `RegistrationResponseJSON` for the server.
  Future<Map<String, dynamic>> create(Map<String, dynamic> options) async {
    try {
      final request = RegisterRequestType.fromJson(options);
      final response = await _authenticator.register(request);
      return response.toJson();
    } catch (error) {
      throw _translate(error);
    }
  }

  /// Signs the server's challenge with a passkey of the user's choice
  /// (discoverable credentials: no email needed) and returns the
  /// `AuthenticationResponseJSON`.
  Future<Map<String, dynamic>> authenticate(Map<String, dynamic> options) async {
    try {
      final request = AuthenticateRequestType.fromJson(
        options,
        mediation: MediationType.Optional,
        // Offer every way in (including a phone nearby) instead of failing
        // silently when no passkey is stored on this device.
        preferImmediatelyAvailableCredentials: false,
      );
      final response = await _authenticator.authenticate(request);
      return response.toJson();
    } catch (error) {
      throw _translate(error);
    }
  }

  @visibleForTesting
  static AppException translate(Object error) => _translate(error);

  static AppException _translate(Object error) {
    if (error is AppException) return error;
    final text = error.toString();
    return switch (error) {
      PasskeyAuthCancelledException() => const CancelledException(),
      NoCredentialsAvailableException() => const UnexpectedException(
        'No passkey for Dispatch was found on this device. Sign in with your password, then add a passkey on the Account page.',
      ),
      ExcludeCredentialsCanNotBeRegisteredException() => const UnexpectedException(
        'This device already holds a passkey for your account.',
      ),
      DomainNotAssociatedException() => const UnexpectedException(
        'Passkeys are not set up for this server. See "Passkeys on Android and iOS" in the user manual.',
      ),
      DeviceNotSupportedException() || PasskeyUnsupportedException() => const UnexpectedException(
        'This device does not support passkeys.',
      ),
      TimeoutException() => const UnexpectedException('The passkey prompt timed out. Try again.'),
      FormatException() => const BadResponseException(),
      // Browsers report a dismissed prompt as NotAllowedError.
      _ when text.contains('NotAllowedError') || text.contains('cancel') =>
        const CancelledException(),
      _ => const UnexpectedException('The passkey could not be used. Try again.'),
    };
  }
}
