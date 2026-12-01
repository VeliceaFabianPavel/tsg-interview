import 'package:flutter/foundation.dart';

import '../../../core/security/safe_url.dart';

/// A story from the Hacker News front page: the fields the brief asks for
/// (title, publication date, author, number of comments, points) plus the
/// id and the link.
@immutable
class Story {
  const Story({
    required this.id,
    required this.title,
    required this.author,
    required this.publishedAt,
    required this.points,
    required this.commentCount,
    this.url,
  });

  /// The Hacker News item id.
  final int id;

  final String title;

  /// The article the story links to. `null` for text posts such as
  /// "Ask HN", whose content lives on Hacker News itself, and for links
  /// that did not pass [SafeUrl.parse].
  final Uri? url;

  final String author;

  /// When the story was submitted, in UTC.
  final DateTime publishedAt;

  final int points;
  final int commentCount;

  /// What opens when the story is selected: the article, or the discussion
  /// when the story has no article.
  Uri get link => url ?? discussionUrl;

  /// The story's page on Hacker News.
  Uri get discussionUrl => SafeUrl.hackerNewsItem(id);

  /// The article's host for display, e.g. `example.com`.
  String? get host => SafeUrl.displayHost(url);

  Story copyWith({String? title, int? points, int? commentCount}) => Story(
    id: id,
    title: title ?? this.title,
    url: url,
    author: author,
    publishedAt: publishedAt,
    points: points ?? this.points,
    commentCount: commentCount ?? this.commentCount,
  );

  /// The persisted form, used by the favourites store.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'url': url?.toString(),
    'author': author,
    'publishedAt': publishedAt.toUtc().toIso8601String(),
    'points': points,
    'commentCount': commentCount,
  };

  /// Reads the persisted form. Returns `null` when a required field is
  /// missing or has the wrong type, so one damaged entry cannot break the
  /// whole list.
  static Story? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final title = json['title'];
    final author = json['author'];
    final published = json['publishedAt'];
    if (id is! int || title is! String || author is! String) return null;
    if (published is! String) return null;
    final publishedAt = DateTime.tryParse(published);
    if (publishedAt == null) return null;
    final points = json['points'];
    final comments = json['commentCount'];
    return Story(
      id: id,
      title: title,
      url: SafeUrl.parse(json['url'] as String?),
      author: author,
      publishedAt: publishedAt.toUtc(),
      points: points is int ? points : 0,
      commentCount: comments is int ? comments : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Story &&
      other.id == id &&
      other.title == title &&
      other.url == url &&
      other.author == author &&
      other.publishedAt == publishedAt &&
      other.points == points &&
      other.commentCount == commentCount;

  @override
  int get hashCode => Object.hash(id, title, url, author, publishedAt, points, commentCount);

  @override
  String toString() => 'Story($id, "$title")';
}
