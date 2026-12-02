import 'package:flutter/foundation.dart';

import '../../../core/security/hn_markup.dart';
import '../../news/domain/story_detail.dart';

/// A top-level comment that drew a long sub-thread.
@immutable
class ThreadHighlight {
  const ThreadHighlight({
    required this.commentId,
    required this.author,
    required this.preview,
    required this.replies,
    required this.depth,
  });

  final int commentId;
  final String author;

  /// The first words of the comment, as plain text.
  final String preview;

  /// Visible replies below the comment, at any depth.
  final int replies;

  /// Levels of replies below the comment.
  final int depth;
}

/// How many comments one person wrote in the discussion.
typedef Participation = ({String author, int comments});

/// Discussion Pulse: what the shape of a discussion says about a story,
/// computed from the comment tree returned by `items/:id`.
///
/// Hacker News shows a discussion as a long tree. The pulse condenses it
/// into a few figures a reader can take in at a glance before deciding
/// whether the story is worth a slot in their calendar: how lively the
/// discussion is, when it happened, who carried it, which threads went
/// deepest, and whether the person who posted the story took part.
@immutable
class DiscussionPulse {
  const DiscussionPulse({
    required this.commentCount,
    required this.participantCount,
    required this.maxDepth,
    required this.hourly,
    required this.afterFirstDay,
    required this.topParticipants,
    required this.liveliestThreads,
    required this.posterComments,
    required this.pointsPerHour,
    this.firstCommentAfter,
  });

  /// Hours shown in the activity chart.
  static const chartHours = 24;

  final int commentCount;
  final int participantCount;

  /// Deepest level of the tree; 1 when there are only top-level comments.
  final int maxDepth;

  /// Comments written in each of the first [chartHours] hours after the
  /// story was posted.
  final List<int> hourly;

  /// Comments written later than that.
  final int afterFirstDay;

  /// How long the story waited for its first comment.
  final Duration? firstCommentAfter;

  /// The five most active participants, most comments first.
  final List<Participation> topParticipants;

  /// The three top-level comments with the largest sub-threads.
  final List<ThreadHighlight> liveliestThreads;

  /// Comments written by the person who posted the story.
  final int posterComments;

  /// Points earned per hour since the story was posted.
  final double pointsPerHour;

  /// The hour (0-based, after posting) with the most comments, or `null`
  /// when there are no comments.
  int? get peakHour {
    var best = -1;
    var bestCount = 0;
    for (var i = 0; i < hourly.length; i++) {
      if (hourly[i] > bestCount) {
        best = i;
        bestCount = hourly[i];
      }
    }
    return best < 0 ? null : best;
  }

  /// Share of the first day's comments written in the first [hours] hours.
  double shareOfFirstHours(int hours) {
    final firstDay = hourly.fold(0, (a, b) => a + b);
    if (firstDay == 0) return 0;
    final early = hourly.take(hours).fold(0, (a, b) => a + b);
    return early / firstDay;
  }

  static DiscussionPulse analyze(StoryDetail detail, {required DateTime now}) {
    final story = detail.story;
    final posted = story.publishedAt;
    final hourly = List<int>.filled(chartHours, 0);
    final perAuthor = <String, int>{};
    var afterFirstDay = 0;
    var count = 0;
    var maxDepth = 0;
    var posterComments = 0;
    DateTime? firstComment;

    // Iterative walk: no recursion, whatever the depth of the thread.
    final stack = <(Comment, int)>[for (final c in detail.comments.reversed) (c, 1)];
    while (stack.isNotEmpty) {
      final (comment, depth) = stack.removeLast();
      for (final reply in comment.replies.reversed) {
        stack.add((reply, depth + 1));
      }
      if (comment.isDeleted) continue;
      count++;
      if (depth > maxDepth) maxDepth = depth;
      final author = comment.author!;
      perAuthor[author] = (perAuthor[author] ?? 0) + 1;
      if (author == story.author) posterComments++;
      final at = comment.publishedAt;
      if (firstComment == null || at.isBefore(firstComment)) firstComment = at;
      final hour = at.difference(posted).inMinutes ~/ 60;
      if (hour >= 0 && hour < chartHours) {
        hourly[hour]++;
      } else if (hour >= chartHours) {
        afterFirstDay++;
      }
    }

    final participants = perAuthor.entries.map((e) => (author: e.key, comments: e.value)).toList()
      ..sort((a, b) {
        final byCount = b.comments.compareTo(a.comments);
        return byCount != 0 ? byCount : a.author.compareTo(b.author);
      });

    final threads = [
      for (final c in detail.comments)
        if (!c.isDeleted && c.replyCount > 0)
          ThreadHighlight(
            commentId: c.id,
            author: c.author!,
            preview: _preview(c.html),
            replies: c.replyCount,
            depth: _depthBelow(c),
          ),
    ]..sort((a, b) => b.replies.compareTo(a.replies));

    final age = now.difference(posted);
    final hours = age.inMinutes / 60;

    return DiscussionPulse(
      commentCount: count,
      participantCount: perAuthor.length,
      maxDepth: maxDepth,
      hourly: List.unmodifiable(hourly),
      afterFirstDay: afterFirstDay,
      firstCommentAfter: firstComment?.difference(posted),
      topParticipants: List.unmodifiable(participants.take(5)),
      liveliestThreads: List.unmodifiable(threads.take(3)),
      posterComments: posterComments,
      pointsPerHour: hours < 1 ? story.points.toDouble() : story.points / hours,
    );
  }

  static String _preview(String? html) {
    final text = HnMarkup.toPlainText(html).replaceAll(RegExp(r'\s+'), ' ');
    return text.length <= 140 ? text : '${text.substring(0, 139).trimRight()}…';
  }

  static int _depthBelow(Comment root) {
    var deepest = 0;
    final stack = <(Comment, int)>[for (final r in root.replies) (r, 1)];
    while (stack.isNotEmpty) {
      final (c, d) = stack.removeLast();
      if (d > deepest) deepest = d;
      for (final r in c.replies) {
        stack.add((r, d + 1));
      }
    }
    return deepest;
  }
}
