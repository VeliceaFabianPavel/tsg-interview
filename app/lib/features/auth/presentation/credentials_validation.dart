/// Client-side checks of the sign-in and registration forms.
///
/// They exist for quick feedback only: the server applies the same rules
/// (and more, such as the list of common passwords) and is the authority.
abstract final class CredentialsValidation {
  static const minPasswordLength = 12;
  static const maxPasswordLength = 128;
  static const maxEmailLength = 254;
  static const maxNameLength = 60;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your email address.';
    if (v.length > maxEmailLength || !_email.hasMatch(v)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? passwordForSignIn(String? value) =>
      (value == null || value.isEmpty) ? 'Enter your password.' : null;

  static String? newPassword(String? value, {String? email}) {
    final v = value ?? '';
    if (v.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters.';
    }
    if (v.length > maxPasswordLength) {
      return 'Use at most $maxPasswordLength characters.';
    }
    if (v.trim().isEmpty) return 'The password cannot be only spaces.';
    if (email != null &&
        email.trim().isNotEmpty &&
        v.toLowerCase().contains(email.trim().toLowerCase())) {
      return 'The password must not contain your email address.';
    }
    if (RegExp(r'^(.)\1+$').hasMatch(v)) return 'Do not repeat a single character.';
    return null;
  }

  static String? displayName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your name.';
    if (v.length > maxNameLength) return 'Use at most $maxNameLength characters.';
    if (RegExp(r'[\x00-\x1F\x7F<>]').hasMatch(v)) return 'Remove the special characters.';
    return null;
  }
}
