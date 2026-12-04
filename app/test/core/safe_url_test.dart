import 'package:dispatch/core/security/safe_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SafeUrl.parse', () {
    test('accepts ordinary web links', () {
      expect(
        SafeUrl.parse('https://example.com/a?b=c#d'),
        Uri.parse('https://example.com/a?b=c#d'),
      );
      expect(SafeUrl.parse('  http://example.com  '), Uri.parse('http://example.com'));
      expect(SafeUrl.parse('HTTPS://EXAMPLE.COM/'), isNotNull);
    });

    for (final raw in [
      'javascript:alert(1)',
      'JavaScript:alert(1)',
      'data:text/html,<script>alert(1)</script>',
      'file:///etc/passwd',
      'intent://scan/#Intent;scheme=zxing;end',
      'mailto:someone@example.com',
      'tel:+40123456789',
      'myapp://open',
      'https://user:secret@example.com/',
      'https:///no-host',
      '//example.com/protocol-relative',
      '/relative/path',
      'java\tscript:alert(1)',
      'https://exa mple.com',
      'https://example.com/\u0000',
      '',
      null,
    ]) {
      test(
        'refuses ${raw == null ? 'null' : '"${raw.replaceAll('\t', r'\t').replaceAll('\u0000', r'\0')}"'}',
        () {
          expect(SafeUrl.parse(raw), isNull);
        },
      );
    }

    test('refuses links longer than ${SafeUrl.maxLength} characters', () {
      final long = 'https://example.com/${'a' * SafeUrl.maxLength}';
      expect(SafeUrl.parse(long), isNull);
    });
  });

  test('builds Hacker News links from the id only', () {
    expect(
      SafeUrl.hackerNewsItem(46100001).toString(),
      'https://news.ycombinator.com/item?id=46100001',
    );
  });

  test('shows a short host', () {
    expect(SafeUrl.displayHost(Uri.parse('https://www.Example.com/x')), 'example.com');
    expect(SafeUrl.displayHost(Uri.parse('https://blog.example.com')), 'blog.example.com');
    expect(SafeUrl.displayHost(null), isNull);
  });
}
