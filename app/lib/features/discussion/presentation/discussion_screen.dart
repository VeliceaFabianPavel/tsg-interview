import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/home_shell.dart';
import '../../../app/theme/palette.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/providers.dart';
import '../../../core/time/formatting.dart';
import '../../../shared/open_link.dart';
import '../../../shared/widgets/hn_markup_text.dart';
import '../../../shared/widgets/state_views.dart';
import '../../calendar/presentation/calendar_export_sheet.dart';
import '../../favorites/presentation/favorite_button.dart';
import '../../news/application/news_providers.dart';
import '../../news/domain/story.dart';
import '../../news/domain/story_detail.dart';
import '../domain/discussion_pulse.dart';
import 'pulse_section.dart';

/// A story's page in the app: its details from `items/:id`, the
/// Discussion Pulse and the full comment thread.
class DiscussionScreen extends ConsumerStatefulWidget {
  const DiscussionScreen({super.key, required this.storyId, this.preview});

  final int storyId;

  /// The story as the list showed it, so the header appears immediately
  /// while the details load.
  final Story? preview;

  @override
  ConsumerState<DiscussionScreen> createState() => _DiscussionScreenState();
}

class _DiscussionScreenState extends ConsumerState<DiscussionScreen> {
  /// Comments whose replies are hidden.
  final _collapsed = <int>{};

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(storyDetailProvider(widget.storyId));
    final detail = async.value;
    final story = detail?.story ?? widget.preview;
    final now = ref.watch(clockProvider).now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Discussion'),
        actions: [
          if (story != null) ...[
            IconButton(
              tooltip: 'Add to calendar',
              icon: const Icon(Icons.event_outlined),
              onPressed: () => exportToCalendar(context, [story]),
            ),
            FavoriteButton(story: story),
          ],
        ],
      ),
      // Kept to the same readable column as the main pages.
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: HomeShell.maxContentWidth),
          child: CustomScrollView(
            slivers: [
              if (story != null)
                SliverToBoxAdapter(
                  child: _StoryHeader(story: story, now: now),
                ),
              if (detail?.text != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: HnMarkupText(detail!.text),
                  ),
                ),
              ...switch (async) {
                AsyncData(:final value) => _discussion(value, now),
                AsyncError(:final error) => [
                  SliverToBoxAdapter(
                    child: ErrorState(
                      message: describeError(error),
                      onRetry: () => ref.invalidate(storyDetailProvider(widget.storyId)),
                    ),
                  ),
                ],
                _ => [
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  ),
                ],
              },
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _discussion(StoryDetail detail, DateTime now) {
    final pulse = DiscussionPulse.analyze(detail, now: now);
    final rows = _visibleRows(detail.comments);
    return [
      SliverToBoxAdapter(
        child: PulseSection(pulse: pulse, poster: detail.story.author),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Semantics(
            header: true,
            container: true,
            child: Text(
              detail.comments.isEmpty ? 'No comments yet' : 'Comments',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
      ),
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final (comment, depth) = rows[i];
          return _CommentRow(
            comment: comment,
            depth: depth,
            now: now,
            collapsed: _collapsed.contains(comment.id),
            onToggle: comment.replies.isEmpty
                ? null
                : () => setState(() {
                    if (!_collapsed.remove(comment.id)) _collapsed.add(comment.id);
                  }),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 48)),
    ];
  }

  /// The tree as a flat list of (comment, depth), skipping the replies of
  /// collapsed comments. A flat list lets the thread be built lazily, so
  /// even a discussion with thousands of comments scrolls smoothly.
  List<(Comment, int)> _visibleRows(List<Comment> roots) {
    final rows = <(Comment, int)>[];
    final stack = <(Comment, int)>[for (final c in roots.reversed) (c, 0)];
    while (stack.isNotEmpty) {
      final (comment, depth) = stack.removeLast();
      rows.add((comment, depth));
      if (_collapsed.contains(comment.id)) continue;
      for (final reply in comment.replies.reversed) {
        stack.add((reply, depth + 1));
      }
    }
    return rows;
  }
}

class _StoryHeader extends StatelessWidget {
  const _StoryHeader({required this.story, required this.now});

  final Story story;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (story.host != null) Text(story.host!, style: text.bodySmall),
          const SizedBox(height: 4),
          Text(story.title, style: text.headlineSmall),
          const SizedBox(height: 10),
          Text(
            [
              Formatting.plural(story.points, 'point'),
              Formatting.plural(story.commentCount, 'comment'),
              'by ${story.author}',
              Formatting.dateTime(story.publishedAt),
            ].join('  ·  '),
            style: text.bodySmall,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => openExternal(context, story.link),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(story.url == null ? 'Open on Hacker News' : 'Read the article'),
              ),
              if (story.url != null)
                OutlinedButton(
                  onPressed: () => openExternal(context, story.discussionUrl),
                  child: const Text('Open on Hacker News'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow({
    required this.comment,
    required this.depth,
    required this.now,
    required this.collapsed,
    this.onToggle,
  });

  final Comment comment;
  final int depth;
  final DateTime now;
  final bool collapsed;
  final VoidCallback? onToggle;

  /// Beyond this depth replies stop moving right, so deep threads stay
  /// readable on a phone.
  static const maxIndent = 6;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final indent = depth.clamp(0, maxIndent) * 14.0;
    final replies = comment.replyCount;

    return Padding(
      padding: EdgeInsets.only(left: 20 + indent, right: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: depth == 0 ? palette.line : palette.inkFaint.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              comment.isDeleted
                  ? '[deleted]'
                  : '${comment.author} · ${Formatting.relative(comment.publishedAt, now)}',
              style: text.bodySmall?.copyWith(color: palette.ink, fontWeight: FontWeight.w600),
            ),
            if (!comment.isDeleted && !collapsed) ...[
              const SizedBox(height: 4),
              HnMarkupText(comment.html, style: text.bodyMedium),
            ],
            if (onToggle != null)
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  foregroundColor: palette.inkMuted,
                  textStyle: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                onPressed: onToggle,
                icon: Icon(
                  collapsed ? Icons.unfold_more_rounded : Icons.unfold_less_rounded,
                  size: 16,
                ),
                label: Text(
                  collapsed
                      ? 'Show ${Formatting.plural(replies, 'reply', 'replies')}'
                      : 'Hide ${Formatting.plural(replies, 'reply', 'replies')}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
