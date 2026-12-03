import 'package:flutter/foundation.dart';

import 'safe_url.dart';

/// Hacker News comment bodies arrive as a small subset of HTML
/// (`<p>`, `<i>`, `<a href>`, `<pre><code>`) with HTML entities.
///
/// Rendering that HTML in a web view would mean trusting markup written by
/// anyone. Instead, [HnMarkup.parse] reads it with an allow-list: it keeps
/// the text, understands the four tags above and drops every other tag.
/// The result is plain data ([HnBlock]s of [HnInline]s) that the interface
/// draws with ordinary text widgets. Links keep their target only when it
/// passes [SafeUrl.parse].
abstract final class HnMarkup {
  /// Inputs longer than this are cut: no real comment comes close.
  static const maxInputLength = 100000;

  static List<HnBlock> parse(String? html) {
    if (html == null || html.isEmpty) return const [];
    final source = html.length > maxInputLength ? html.substring(0, maxInputLength) : html;
    return _Parser(source).run();
  }

  /// The comment as plain text, paragraphs separated by blank lines.
  /// Used for previews and for search.
  static String toPlainText(String? html) {
    return parse(html)
        .map(
          (block) => switch (block) {
            HnParagraph(:final inlines) => inlines.map((i) => i.text).join(),
            HnCodeBlock(:final code) => code,
          },
        )
        .join('\n\n')
        .trim();
  }

  static final _entity = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);');
  static const _named = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '};

  /// Decodes the entities Hacker News uses (`&#x27;`, `&#x2F;`, `&quot;`
  /// ...). Unknown entities are left as they are. Code points that are not
  /// valid characters are replaced with U+FFFD.
  static String decodeEntities(String input) {
    return input.replaceAllMapped(_entity, (m) {
      final body = m.group(1)!;
      if (body.startsWith('#')) {
        final isHex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
        final value = int.tryParse(
          isHex ? body.substring(2) : body.substring(1),
          radix: isHex ? 16 : 10,
        );
        if (value == null ||
            value <= 0 ||
            value > 0x10FFFF ||
            (value >= 0xD800 && value <= 0xDFFF)) {
          return '�';
        }
        return String.fromCharCode(value);
      }
      return _named[body.toLowerCase()] ?? m.group(0)!;
    });
  }
}

/// A block of a comment: a paragraph of formatted text, or code.
@immutable
sealed class HnBlock {
  const HnBlock();
}

final class HnParagraph extends HnBlock {
  const HnParagraph(this.inlines);
  final List<HnInline> inlines;
}

final class HnCodeBlock extends HnBlock {
  const HnCodeBlock(this.code);
  final String code;
}

/// A run of text inside a paragraph.
@immutable
class HnInline {
  const HnInline(this.text, {this.italic = false, this.link});

  final String text;
  final bool italic;

  /// The target of a link, only when it is safe to open.
  final Uri? link;

  @override
  bool operator ==(Object other) =>
      other is HnInline && other.text == text && other.italic == italic && other.link == link;

  @override
  int get hashCode => Object.hash(text, italic, link);

  @override
  String toString() => 'HnInline(${italic ? 'i:' : ''}${link != null ? 'a[$link]:' : ''}$text)';
}

class _Parser {
  _Parser(this.source);

  final String source;
  final _blocks = <HnBlock>[];
  var _inlines = <HnInline>[];
  final _text = StringBuffer();
  var _italic = 0;
  Uri? _link;
  var _inPre = false;
  final _code = StringBuffer();

  /// Inside `<script>` or `<style>` (never sent by Hacker News, which
  /// escapes markup), everything up to the closing tag is dropped, the way
  /// a browser would not display it either.
  String? _droppingUntil;

  static final _tag = RegExp(r'<\s*(/?)\s*([a-zA-Z]+)([^>]*)>');
  static final _href = RegExp(
    r'''href\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''',
    caseSensitive: false,
  );

  List<HnBlock> run() {
    var index = 0;
    for (final match in _tag.allMatches(source)) {
      _addText(source.substring(index, match.start));
      _handleTag(
        closing: match.group(1)!.isNotEmpty,
        name: match.group(2)!.toLowerCase(),
        attributes: match.group(3) ?? '',
      );
      index = match.end;
    }
    // A '<' that never closes is text, not a tag.
    _addText(source.substring(index));
    _endPre();
    _endParagraph();
    return List.unmodifiable(_blocks);
  }

  void _addText(String raw) {
    if (raw.isEmpty || _droppingUntil != null) return;
    final text = HnMarkup.decodeEntities(raw);
    if (_inPre) {
      _code.write(text);
    } else {
      _text.write(text);
    }
  }

  void _handleTag({required bool closing, required String name, required String attributes}) {
    if (_droppingUntil != null) {
      if (closing && name == _droppingUntil) _droppingUntil = null;
      return;
    }
    switch (name) {
      case 'script' || 'style' when !closing:
        _droppingUntil = name;
      case 'p' when !closing:
        _endParagraph();
      case 'br':
        if (_inPre) {
          _code.write('\n');
        } else {
          _text.write('\n');
        }
      case 'i' || 'em':
        _flushRun();
        _italic = closing ? (_italic - 1).clamp(0, 8) : _italic + 1;
      case 'a':
        _flushRun();
        if (closing) {
          _link = null;
        } else {
          final m = _href.firstMatch(attributes);
          final raw = m?.group(1) ?? m?.group(2) ?? m?.group(3);
          _link = SafeUrl.parse(raw == null ? null : HnMarkup.decodeEntities(raw));
        }
      case 'pre':
        if (closing) {
          _endPre();
        } else {
          _endParagraph();
          _inPre = true;
        }
      default:
        // <code> inside <pre> and every unknown tag: keep the text only.
        break;
    }
  }

  void _flushRun() {
    if (_text.isEmpty) return;
    _inlines.add(HnInline(_text.toString(), italic: _italic > 0, link: _link));
    _text.clear();
  }

  void _endParagraph() {
    _flushRun();
    final inlines = _trim(_inlines);
    if (inlines.isNotEmpty) _blocks.add(HnParagraph(List.unmodifiable(inlines)));
    _inlines = <HnInline>[];
  }

  void _endPre() {
    if (!_inPre) return;
    _inPre = false;
    final code = _code.toString().replaceAll(RegExp(r'^\n+|\s+$'), '');
    if (code.isNotEmpty) _blocks.add(HnCodeBlock(code));
    _code.clear();
  }

  /// Removes leading and trailing whitespace of a paragraph.
  static List<HnInline> _trim(List<HnInline> inlines) {
    final result = [...inlines];
    while (result.isNotEmpty && result.first.text.trim().isEmpty) {
      result.removeAt(0);
    }
    while (result.isNotEmpty && result.last.text.trim().isEmpty) {
      result.removeLast();
    }
    if (result.isEmpty) return result;
    final first = result.first;
    result[0] = HnInline(first.text.trimLeft(), italic: first.italic, link: first.link);
    final last = result.last;
    result[result.length - 1] = HnInline(
      last.text.trimRight(),
      italic: last.italic,
      link: last.link,
    );
    return result;
  }
}
