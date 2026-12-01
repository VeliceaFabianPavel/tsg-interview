import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/typography.dart';
import '../../core/security/hn_markup.dart';
import '../open_link.dart';

/// Draws Hacker News markup that [HnMarkup.parse] has already reduced to
/// plain data: paragraphs, italics, links and code blocks. No HTML is ever
/// interpreted here, and only links that passed the URL check are tappable.
class HnMarkupText extends StatefulWidget {
  const HnMarkupText(this.html, {super.key, this.style});

  final String? html;
  final TextStyle? style;

  @override
  State<HnMarkupText> createState() => _HnMarkupTextState();
}

class _HnMarkupTextState extends State<HnMarkupText> {
  late List<HnBlock> _blocks;
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _blocks = HnMarkup.parse(widget.html);
  }

  @override
  void didUpdateWidget(HnMarkupText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _blocks = HnMarkup.parse(widget.html);
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final palette = context.palette;
    final base = widget.style ?? Theme.of(context).textTheme.bodyMedium!;
    final children = <Widget>[];
    for (final block in _blocks) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(switch (block) {
        HnParagraph(:final inlines) => Text.rich(
          TextSpan(
            style: base,
            children: [
              for (final inline in inlines)
                TextSpan(
                  text: inline.text,
                  style: TextStyle(
                    fontStyle: inline.italic ? FontStyle.italic : null,
                    color: inline.link != null ? palette.accent : null,
                    decoration: inline.link != null ? TextDecoration.underline : null,
                    decorationColor: palette.accent.withValues(alpha: 0.4),
                  ),
                  recognizer: inline.link == null ? null : _tap(inline.link!),
                ),
            ],
          ),
        ),
        HnCodeBlock(:final code) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: palette.raised, borderRadius: BorderRadius.circular(4)),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code,
              style: TextStyle(
                fontFamily: Fonts.mono,
                fontSize: 12.5,
                color: palette.ink,
                height: 1.45,
              ),
            ),
          ),
        ),
      });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  TapGestureRecognizer _tap(Uri link) {
    final recognizer = TapGestureRecognizer()..onTap = () => openExternal(context, link);
    _recognizers.add(recognizer);
    return recognizer;
  }
}
