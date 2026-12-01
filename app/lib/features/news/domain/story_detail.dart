import 'package:flutter/foundation.dart';

import 'story.dart';

/// A story with its full discussion, from `items/:id`.
@immutable
class StoryDetail {
  const StoryDetail({required this.story, required this.comments, this.text});

  /// The story. Its [Story.commentCount] is computed from [comments], since
  /// the item endpoint does not report it.
  final Story story;

  /// The body of a text post ("Ask HN"), as Hacker News markup.
  final String? text;

  /// The top-level comments, each with its replies.
  final List<Comment> comments;
}

/// A comment and its replies.
@immutable
class Comment {
  Comment({
    required this.id,
    required this.publishedAt,
    required this.replies,
    this.author,
    this.html,
  });

  final int id;

  /// `null` when the comment was deleted or flagged.
  final String? author;

  /// The comment body as Hacker News markup; `null` when deleted.
  final String? html;

  final DateTime publishedAt;
  final List<Comment> replies;

  /// A deleted comment still holds its place in the thread when it has
  /// replies; it is shown as "[deleted]".
  bool get isDeleted => author == null || html == null;

  /// Number of visible comments below this one. Computed once: the thread
  /// view asks for it at every level.
  late final int replyCount = countComments(replies);
}

/// Counts the visible comments of a thread.
int countComments(List<Comment> comments) =>
    comments.fold(0, (sum, c) => sum + c.replyCount + (c.isDeleted ? 0 : 1));
