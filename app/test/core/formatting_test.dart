import 'package:dispatch/core/time/formatting.dart';
import 'package:dispatch/features/auth/presentation/credentials_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Formatting', () {
    final now = DateTime(2026, 12, 4, 10);

    test('relative times', () {
      expect(Formatting.relative(now.subtract(const Duration(seconds: 20)), now), 'just now');
      expect(Formatting.relative(now.add(const Duration(minutes: 5)), now), 'just now');
      expect(Formatting.relative(now.subtract(const Duration(minutes: 12)), now), '12 min ago');
      expect(Formatting.relative(now.subtract(const Duration(hours: 3)), now), '3 h ago');
      expect(Formatting.relative(now.subtract(const Duration(hours: 30)), now), 'yesterday');
      expect(Formatting.relative(now.subtract(const Duration(days: 3)), now), '3 days ago');
      expect(Formatting.relative(DateTime(2026, 11, 2), now), '2 Nov 2026');
    });

    test('story dates show the year only when it is not this one', () {
      expect(Formatting.storyDate(DateTime(2026, 12, 3, 19, 40), now), 'Thu 3 Dec, 19:40');
      expect(Formatting.storyDate(DateTime(2025, 12, 3, 19, 40), now), '3 Dec 2025, 19:40');
    });

    test('compact counts and plurals', () {
      expect(Formatting.count(980), '980');
      expect(Formatting.count(1000), '1k');
      expect(Formatting.count(1240), '1.2k');
      expect(Formatting.count(14100), '14k');
      expect(Formatting.plural(1, 'comment'), '1 comment');
      expect(Formatting.plural(2, 'comment'), '2 comments');
      expect(Formatting.plural(3, 'story', 'stories'), '3 stories');
      expect(Formatting.hour(8), '08:00');
    });
  });

  group('CredentialsValidation', () {
    test('email', () {
      expect(CredentialsValidation.email(''), 'Enter your email address.');
      expect(CredentialsValidation.email('ana@'), 'Enter a valid email address.');
      expect(CredentialsValidation.email(' ana@example.com '), isNull);
    });

    test('new password', () {
      expect(CredentialsValidation.newPassword('short'), 'Use at least 12 characters.');
      expect(CredentialsValidation.newPassword('a' * 129), 'Use at most 128 characters.');
      expect(CredentialsValidation.newPassword(' ' * 12), 'The password cannot be only spaces.');
      expect(
        CredentialsValidation.newPassword('aaaaaaaaaaaa'),
        'Do not repeat a single character.',
      );
      expect(
        CredentialsValidation.newPassword('my ana@example.com pw', email: 'ana@example.com'),
        'The password must not contain your email address.',
      );
      expect(
        CredentialsValidation.newPassword('river stone lamp 42', email: 'ana@example.com'),
        isNull,
      );
    });

    test('display name', () {
      expect(CredentialsValidation.displayName(''), 'Enter your name.');
      expect(CredentialsValidation.displayName('<b>Ana</b>'), 'Remove the special characters.');
      expect(CredentialsValidation.displayName('x' * 61), 'Use at most 60 characters.');
      expect(CredentialsValidation.displayName('Ana Popescu'), isNull);
    });
  });
}
