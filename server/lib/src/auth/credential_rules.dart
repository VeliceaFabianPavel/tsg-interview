import '../http/api_error.dart';

/// Rules for what people type in: email, display name, password.
///
/// The password rules follow NIST SP 800-63B: length matters, composition
/// rules ("one digit, one symbol") do not. So: at least 12 characters,
/// at most 128 (Argon2 would accept more, but nobody types more), any
/// characters at all, not the email address, and not a known-common
/// password.
abstract final class CredentialRules {
  static const minPasswordLength = 12;
  static const maxPasswordLength = 128;
  static const maxEmailLength = 254;
  static const maxDisplayNameLength = 60;

  // Deliberately simple: one "@", something on each side, a dot in the
  // domain, no spaces or control characters. Real validation is the
  // ability to receive mail.
  static final _email = RegExp(r'^[^\s@<>()\[\],;:"\\]{1,64}@[A-Za-z0-9.-]+\.[A-Za-z]{2,63}$');
  static final _controls = RegExp(r'[\x00-\x1F\x7F<>]');

  /// Lower-cases and trims an email address, or throws 400.
  static String normalizeEmail(Object? value) {
    if (value is! String) {
      throw const ApiError.badRequest('Enter your email address.', code: 'invalid_email');
    }
    final email = value.trim().toLowerCase();
    if (email.length > maxEmailLength || !_email.hasMatch(email)) {
      throw const ApiError.badRequest('Enter a valid email address.', code: 'invalid_email');
    }
    return email;
  }

  static String displayName(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw const ApiError.badRequest('Enter your name.', code: 'invalid_display_name');
    }
    final name = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.length > maxDisplayNameLength || _controls.hasMatch(name)) {
      throw const ApiError.badRequest(
        'Your name can have up to 60 characters, without < or >.',
        code: 'invalid_display_name',
      );
    }
    return name;
  }

  /// Checks a new password. Throws 400 with a message that says what to
  /// change.
  static void newPassword(Object? value, {required String email}) {
    if (value is! String) {
      throw const ApiError.badRequest('Choose a password.', code: 'weak_password');
    }
    final length = value.runes.length;
    if (length < minPasswordLength) {
      throw const ApiError.badRequest(
        'Use at least 12 characters for your password.',
        code: 'weak_password',
      );
    }
    if (length > maxPasswordLength) {
      throw const ApiError.badRequest(
        'Use at most 128 characters for your password.',
        code: 'weak_password',
      );
    }
    final lower = value.toLowerCase();
    final local = email.split('@').first;
    if (lower.contains(email) || (local.length >= 4 && lower.contains(local))) {
      throw const ApiError.badRequest(
        'Your password must not contain your email address.',
        code: 'weak_password',
      );
    }
    if (value.runes.toSet().length < 4 || _common.contains(lower) || _isSequence(lower)) {
      throw const ApiError.badRequest(
        'This password is too easy to guess. Try a few unrelated words.',
        code: 'weak_password',
      );
    }
  }

  static bool _isSequence(String value) {
    const runs = [
      '0123456789012345678901234567890',
      'abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz',
      'qwertyuiopasdfghjklzxcvbnm',
    ];
    return runs.any((run) => run.contains(value) || run.split('').reversed.join().contains(value));
  }

  /// Common passwords of 12 characters or more, from public breach
  /// corpora. Small on purpose: it catches the obvious, and the length
  /// rule and the throttle do the rest.
  static const _common = {
    'password1234',
    'password12345',
    'password123456',
    'passwordpassword',
    'password1234!',
    'qwerty123456',
    'qwertyuiop123',
    '123456789012',
    '1234567890123',
    '123123123123',
    '111111111111',
    '000000000000',
    'iloveyou1234',
    'administrator',
    'letmein12345',
    'welcome12345',
    'welcome123456',
    'football1234',
    'baseball1234',
    'sunshine1234',
    'princess1234',
    'superman1234',
    'starwars1234',
    'monkey123456',
    'dragon123456',
    'mustang12345',
    'shadow123456',
    'master123456',
    'changeme1234',
    'trustno11234',
    'abc123456789',
    'abcdefghijkl',
    'aa123456789a',
    'q1w2e3r4t5y6',
    '1q2w3e4r5t6y',
    '1qaz2wsx3edc',
    'zaq12wsxcde3',
    'qazwsxedcrfv',
    'asdfghjkl123',
    'zxcvbnm12345',
    'p@ssw0rd1234',
    'passw0rd1234',
    'pa\$\$word1234',
    'correcthorsebatterystaple',
    'dispatch1234',
    'dispatchapp1',
    'hackernews12',
    'ycombinator1',
  };
}
