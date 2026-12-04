import 'package:dispatch/features/discussion/domain/discussion_pulse.dart';
import 'package:dispatch/features/news/domain/story_detail.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  // Posted at 08:00 UTC by "op"; analysed at 12:00, four hours later.
  final posted = DateTime.utc(2026, 12, 4, 8);
  final now = DateTime.utc(2026, 12, 4, 12);

  DiscussionPulse pulse(List<Comment> comments, {int points = 100}) => DiscussionPulse.analyze(
    StoryDetail(
      story: story(author: 'op', publishedAt: posted, points: points),
      comments: comments,
    ),
    now: now,
  );

  test('an empty discussion', () {
    final p = pulse(const []);
    expect(p.commentCount, 0);
    expect(p.participantCount, 0);
    expect(p.maxDepth, 0);
    expect(p.firstCommentAfter, isNull);
    expect(p.liveliestThreads, isEmpty);
    expect(p.pointsPerHour, 25);
  });

  test('counts comments, people and depth, skipping deleted comments', () {
    final p = pulse([
      comment(
        'ana',
        minutes: 12,
        replies: [
          comment('ion', minutes: 40, replies: [comment('ana', minutes: 70)]),
          comment(null, minutes: 50, replies: [comment('op', minutes: 95)]),
        ],
      ),
      comment('maria', minutes: 130),
    ]);
    expect(p.commentCount, 5);
    expect(p.participantCount, 4);
    expect(p.maxDepth, 3);
    expect(p.firstCommentAfter, const Duration(minutes: 12));
    expect(p.posterComments, 1);
  });

  test('buckets comments by hour after posting, and counts the late ones', () {
    final p = pulse([
      comment('a', minutes: 5),
      comment('b', minutes: 59),
      comment('c', minutes: 60),
      comment('d', minutes: 23 * 60 + 59),
      comment('e', minutes: 24 * 60),
      comment('f', minutes: 50 * 60),
    ]);
    expect(p.hourly[0], 2);
    expect(p.hourly[1], 1);
    expect(p.hourly[23], 1);
    expect(p.hourly.fold(0, (a, b) => a + b), 4);
    expect(p.afterFirstDay, 2);
    expect(p.shareOfFirstHours(6), 0.75);
  });

  test('ranks participants by comments, then by name', () {
    final p = pulse([
      for (final a in ['zed', 'amy', 'zed', 'amy', 'bob', 'cat', 'dan', 'eve']) comment(a),
    ]);
    expect(p.topParticipants.map((x) => x.author), ['amy', 'zed', 'bob', 'cat', 'dan']);
    expect(p.topParticipants.first.comments, 2);
  });

  test('finds the threads with the most replies', () {
    final p = pulse([
      comment('small', replies: [comment('x')]),
      comment(
        'big',
        html: '<p>Long <i>thread</i> starter',
        replies: [
          comment(
            'x',
            replies: [
              comment('y', replies: [comment('z')]),
            ],
          ),
          comment('w'),
        ],
      ),
      comment('none'),
    ]);
    expect(p.liveliestThreads.map((t) => t.author), ['big', 'small']);
    final big = p.liveliestThreads.first;
    expect(big.replies, 4);
    expect(big.depth, 3);
    expect(big.preview, 'Long thread starter');
  });

  test('reports points per hour since posting', () {
    expect(pulse(const [], points: 412).pointsPerHour, 103);
  });

  test('copes with a thread much deeper than any real one', () {
    var deep = comment('leaf');
    for (var i = 0; i < 1000; i++) {
      deep = comment('n$i', replies: [deep]);
    }
    final p = pulse([deep]);
    expect(p.maxDepth, 1001);
    expect(p.commentCount, 1001);
  });
}
