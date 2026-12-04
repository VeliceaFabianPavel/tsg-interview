import 'package:dispatch/app/theme/app_theme.dart';
import 'package:dispatch/shared/widgets/hn_markup_text.dart';
import 'package:dispatch/shared/widgets/story_tile.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fixtures.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('StoryTile', () {
    final s = story(
      title: 'The long afterlife of the RSS reader',
      url: 'https://www.blog.example.com/rss',
      author: 'tgrant',
      publishedAt: DateTime(2026, 12, 3, 19, 40),
      points: 389,
      comments: 21,
    );

    testWidgets('shows everything the brief asks for', (tester) async {
      await tester.pumpWidget(_host(StoryTile(story: s, now: DateTime(2026, 12, 4, 10), rank: 2)));
      expect(
        find.textContaining('The long afterlife of the RSS reader', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('blog.example.com', findRichText: true), findsOneWidget);
      expect(find.text('389 points'), findsOneWidget);
      expect(find.text('21 comments'), findsOneWidget);
      expect(find.text('by tgrant'), findsOneWidget);
      expect(find.text('Thu 3 Dec, 19:40'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('the story and its comments are separate targets', (tester) async {
      var opened = 0;
      var discussed = 0;
      await tester.pumpWidget(
        _host(
          StoryTile(
            story: s,
            now: DateTime(2026, 12, 4, 10),
            onOpen: () => opened++,
            onOpenDiscussion: () => discussed++,
          ),
        ),
      );
      await tester.tap(find.text('by tgrant'));
      await tester.tap(find.text('21 comments'));
      expect((opened, discussed), (1, 1));
      expect(find.bySemanticsLabel('21 comments, open the discussion'), findsOneWidget);
    });
  });

  group('HnMarkupText', () {
    List<InlineSpan> spansOf(WidgetTester tester) {
      final spans = <InlineSpan>[];
      for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
        rich.text.visitChildren((span) {
          spans.add(span);
          return true;
        });
      }
      return spans;
    }

    testWidgets('only safe links can be tapped', (tester) async {
      await tester.pumpWidget(
        _host(
          const HnMarkupText(
            '<p>A <a href="https://example.com/x">safe link</a> and '
            '<a href="javascript:alert(1)">an unsafe one</a>.',
          ),
        ),
      );
      final spans = spansOf(tester).whereType<TextSpan>();
      final safe = spans.firstWhere((s) => s.text == 'safe link');
      final unsafe = spans.firstWhere((s) => s.text == 'an unsafe one');
      expect(safe.recognizer, isA<TapGestureRecognizer>());
      expect(unsafe.recognizer, isNull);
    });

    testWidgets('code blocks keep their text', (tester) async {
      await tester.pumpWidget(_host(const HnMarkupText('<pre><code>  x &lt; y\n</code></pre>')));
      expect(find.textContaining('x < y', findRichText: true), findsOneWidget);
    });
  });
}
