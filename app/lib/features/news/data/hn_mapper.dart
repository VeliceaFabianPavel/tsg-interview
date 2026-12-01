import '../../../core/network/app_exception.dart';
import '../../../core/security/safe_url.dart';
import '../domain/story.dart';
import '../domain/story_detail.dart';
import '../domain/story_page.dart';

/// Turns the JSON of the Hacker News API (Algolia) into domain models.
///
/// The API is public and its data is written by users, so nothing is taken
/// on trust: every field is type-checked, missing values get safe defaults,
/// links are validated, and a malformed entry is skipped rather than
/// failing the whole page.
abstract final class HnMapper {
  /// Deepest comment nesting that is read. Real threads stay far below it;
  /// the limit protects against pathological input.
  static const maxCommentDepth = 64;

  /// `GET search?tags=front_page`.
  static StoryPage storyPage(Object? json) {
    if (json is! Map<String, dynamic>) throw const BadResponseException();
    final hits = json['hits'];
    if (hits is! List) throw const BadResponseException();
    final stories = <Story>[];
    final seen = <int>{};
    for (final hit in hits) {
      final story = storyFromHit(hit);
      // The front page can shift between two page requests; never show the
      // same story twice.
      if (story != null && seen.add(story.id)) stories.add(story);
    }
    return StoryPage(
      stories: List.unmodifiable(stories),
      page: _int(json['page']) ?? 0,
      pageCount: _int(json['nbPages']) ?? 1,
    );
  }

  /// One search hit. Returns `null` when it is not a usable story.
  static Story? storyFromHit(Object? hit) {
    if (hit is! Map<String, dynamic>) return null;
    final id = _int(hit['objectID']) ?? _int(hit['story_id']);
    final title = _text(hit['title']);
    if (id == null || title == null) return null;
    return Story(
      id: id,
      title: title,
      url: SafeUrl.parse(hit['url'] is String ? hit['url'] as String : null),
      author: _text(hit['author']) ?? 'unknown',
      publishedAt: _date(hit['created_at_i'], hit['created_at']),
      points: _int(hit['points']) ?? 0,
      commentCount: _int(hit['num_comments']) ?? 0,
    );
  }

  /// `GET items/:id`.
  static StoryDetail storyDetail(Object? json) {
    if (json is! Map<String, dynamic>) throw const BadResponseException();
    final id = _int(json['id']);
    if (id == null) throw const BadResponseException();
    final comments = _comments(json['children'], 0);
    final story = Story(
      id: id,
      title: _text(json['title']) ?? 'Untitled',
      url: SafeUrl.parse(json['url'] is String ? json['url'] as String : null),
      author: _text(json['author']) ?? 'unknown',
      publishedAt: _date(json['created_at_i'], json['created_at']),
      points: _int(json['points']) ?? 0,
      commentCount: countComments(comments),
    );
    return StoryDetail(
      story: story,
      text: json['text'] is String ? json['text'] as String : null,
      comments: comments,
    );
  }

  static List<Comment> _comments(Object? children, int depth) {
    if (children is! List || depth >= maxCommentDepth) return const [];
    final result = <Comment>[];
    for (final child in children) {
      if (child is! Map<String, dynamic>) continue;
      final type = child['type'];
      if (type != null && type != 'comment') continue;
      final id = _int(child['id']);
      if (id == null) continue;
      final replies = _comments(child['children'], depth + 1);
      final author = _text(child['author']);
      final html = child['text'] is String ? child['text'] as String : null;
      // A deleted comment without replies has nothing to show.
      if ((author == null || html == null) && replies.isEmpty) continue;
      result.add(
        Comment(
          id: id,
          author: author,
          html: html,
          publishedAt: _date(child['created_at_i'], child['created_at']),
          replies: replies,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  static int? _int(Object? value) => switch (value) {
    final int v => v,
    final String v => int.tryParse(v),
    _ => null,
  };

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Prefers the Unix timestamp, falls back to the ISO string, and as a
  /// last resort uses the epoch so that sorting still works.
  static DateTime _date(Object? seconds, Object? iso) {
    final s = _int(seconds);
    if (s != null) {
      return DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);
    }
    if (iso is String) {
      final parsed = DateTime.tryParse(iso);
      if (parsed != null) return parsed.toUtc();
    }
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
}
