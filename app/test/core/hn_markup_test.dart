import 'package:dispatch/core/security/hn_markup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<HnInline> inlinesOf(String html) => (HnMarkup.parse(html).single as HnParagraph).inlines;

  test('splits paragraphs on <p>', () {
    final blocks = HnMarkup.parse('First<p>Second<p>Third');
    expect(blocks, hasLength(3));
    expect(HnMarkup.toPlainText('First<p>Second'), 'First\n\nSecond');
  });

  test('keeps italics', () {
    expect(inlinesOf('plain <i>slanted</i> plain'), [
      const HnInline('plain '),
      const HnInline('slanted', italic: true),
      const HnInline(' plain'),
    ]);
  });

  test('keeps safe links and turns unsafe ones into plain text', () {
    final safe = inlinesOf(
      'see <a href="https:&#x2F;&#x2F;example.com&#x2F;x" rel="nofollow">this</a>',
    );
    expect(safe.last, HnInline('this', link: Uri.parse('https://example.com/x')));

    final unsafe = inlinesOf('<a href="javascript:alert(1)">here</a>');
    expect(unsafe.single, const HnInline('here'));
    expect(unsafe.single.link, isNull);
  });

  test('reads code blocks verbatim', () {
    final blocks = HnMarkup.parse('Look:<p><pre><code>  a &lt; b\n  b &gt; c\n</code></pre>');
    expect(blocks.last, isA<HnCodeBlock>());
    expect((blocks.last as HnCodeBlock).code, contains('a < b\n  b > c'));
  });

  test('decodes the entities Hacker News uses', () {
    expect(
      HnMarkup.decodeEntities('it&#x27;s &quot;fine&quot; &amp; &#47; &lt;3'),
      'it\'s "fine" & / <3',
    );
    expect(HnMarkup.decodeEntities('&unknown;'), '&unknown;');
    expect(HnMarkup.decodeEntities('&#xD800; &#0; &#x110000;'), '� � �');
  });

  test('drops scripts, styles and unknown tags, keeping only text', () {
    final text = HnMarkup.toPlainText(
      'Click <a href="javascript:x">here</a>.<script>alert("xss")</script>'
      '<style>p{}</style><img src=x onerror="alert(1)"><b>bold</b>',
    );
    expect(text, 'Click here.bold');
  });

  test('treats a "<" that never closes as text', () {
    expect(HnMarkup.toPlainText('a < b and 3<4'), 'a < b and 3<4');
  });

  test('cuts very long input instead of working on all of it', () {
    final huge = 'x' * (HnMarkup.maxInputLength + 500);
    expect(HnMarkup.toPlainText(huge).length, HnMarkup.maxInputLength);
  });

  test('handles empty input', () {
    expect(HnMarkup.parse(null), isEmpty);
    expect(HnMarkup.parse(''), isEmpty);
  });
}
