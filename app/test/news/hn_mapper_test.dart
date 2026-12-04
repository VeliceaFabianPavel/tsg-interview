import 'package:dispatch/core/network/app_exception.dart';
import 'package:dispatch/features/news/data/hn_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> hit(Map<String, dynamic> overrides) => {
  'objectID': '46100001',
  'title': 'Show HN: Ledgerline',
  'url': 'https://github.com/example/ledgerline',
  'author': 'mirela_c',
  'created_at': '2026-12-04T06:12:00.000Z',
  'created_at_i': 1796364720,
  'points': 412,
  'num_comments': 38,
  ...overrides,
};

void main() {
  group('front page', () {
    test('maps every field the list shows', () {
      final page = HnMapper.storyPage({
        'hits': [hit({})],
        'page': 0,
        'nbPages': 2,
      });
      final s = page.stories.single;
      expect(s.id, 46100001);
      expect(s.title, 'Show HN: Ledgerline');
      expect(s.url, Uri.parse('https://github.com/example/ledgerline'));
      expect(s.author, 'mirela_c');
      expect(s.publishedAt, DateTime.utc(2026, 12, 4, 6, 12));
      expect(s.points, 412);
      expect(s.commentCount, 38);
      expect(page.pageCount, 2);
    });

    test('skips unusable hits and duplicates instead of failing the page', () {
      final page = HnMapper.storyPage({
        'hits': [
          hit({}),
          hit({}), // the same story again
          hit({'objectID': 'x', 'story_id': null}), // no id
          hit({'objectID': '2', 'title': '   '}), // no title
          'not an object',
          hit({'objectID': '3', 'title': 'Kept'}),
        ],
      });
      expect(page.stories.map((s) => s.id), [46100001, 3]);
    });

    test('drops unsafe links and fills in missing values', () {
      final s = HnMapper.storyFromHit(
        hit({
          'url': 'javascript:alert(1)',
          'author': null,
          'points': null,
          'num_comments': 'many',
          'created_at_i': null,
        }),
      )!;
      expect(s.url, isNull);
      expect(s.link, Uri.parse('https://news.ycombinator.com/item?id=46100001'));
      expect(s.author, 'unknown');
      expect(s.points, 0);
      expect(s.commentCount, 0);
      expect(s.publishedAt, DateTime.utc(2026, 12, 4, 6, 12), reason: 'falls back to the ISO date');
    });

    test('refuses an answer that is not a search result', () {
      expect(() => HnMapper.storyPage(['nope']), throwsA(isA<BadResponseException>()));
      expect(() => HnMapper.storyPage({'hits': 'nope'}), throwsA(isA<BadResponseException>()));
    });
  });

  group('item details', () {
    Map<String, dynamic> node(
      int id, {
      String? author = 'a',
      String? text = '<p>t',
      List<Object?> children = const [],
    }) => {
      'id': id,
      'type': 'comment',
      'author': author,
      'text': text,
      'created_at_i': 1796451120 + id,
      'children': children,
    };

    test('builds the comment tree and counts it', () {
      final detail = HnMapper.storyDetail({
        'id': 1,
        'title': 'T',
        'author': 'op',
        'points': 5,
        'created_at_i': 1796364720,
        'children': [
          node(
            2,
            children: [
              node(3),
              node(4, children: [node(5)]),
            ],
          ),
          node(6),
        ],
      });
      expect(detail.comments, hasLength(2));
      expect(detail.comments.first.replies.last.replies.single.id, 5);
      expect(detail.story.commentCount, 5);
    });

    test('drops deleted comments without replies, keeps those with replies', () {
      final detail = HnMapper.storyDetail({
        'id': 1,
        'children': [
          node(2, author: null, text: null),
          node(3, author: null, text: null, children: [node(4)]),
        ],
      });
      expect(detail.comments.single.id, 3);
      expect(detail.comments.single.isDeleted, isTrue);
    });

    test('stops reading at a safe depth', () {
      Map<String, dynamic> chain(int depth) =>
          depth == 0 ? node(9999) : node(depth, children: [chain(depth - 1)]);
      final detail = HnMapper.storyDetail({
        'id': 1,
        'children': [chain(200)],
      });
      var depth = 0;
      var level = detail.comments;
      while (level.isNotEmpty) {
        depth++;
        level = level.single.replies;
      }
      expect(depth, HnMapper.maxCommentDepth);
    });

    test('keeps the text of an Ask HN post', () {
      final detail = HnMapper.storyDetail({'id': 1, 'url': null, 'text': '<p>Question?'});
      expect(detail.text, '<p>Question?');
      expect(detail.story.url, isNull);
    });
  });
}
