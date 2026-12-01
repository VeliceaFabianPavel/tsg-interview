import 'package:material_ui/material_ui.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/typography.dart';
import '../../core/time/formatting.dart';
import '../../features/news/domain/story.dart';

/// One story in a list. The same widget draws the front page and the
/// favourites page, as the brief encourages.
///
/// It shows everything the brief asks for (title, publication date,
/// author, number of comments, points) and leaves the behaviour to its
/// parent: what selecting the story does ([onOpen]), what the comment
/// count does ([onOpenDiscussion]), what sits on the right ([trailing])
/// and an optional line below ([footer]).
class StoryTile extends StatelessWidget {
  const StoryTile({
    super.key,
    required this.story,
    required this.now,
    this.rank,
    this.onOpen,
    this.onOpenDiscussion,
    this.trailing,
    this.footer,
  });

  final Story story;

  /// Used to decide whether the year is shown in the date.
  final DateTime now;

  /// Position on the front page; omitted on the favourites page.
  final int? rank;
  final VoidCallback? onOpen;
  final VoidCallback? onOpenDiscussion;
  final Widget? trailing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final meta = text.bodySmall?.copyWith(
      color: palette.inkMuted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final host = story.host;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.line)),
          ),
          padding: EdgeInsets.fromLTRB(rank == null ? 20 : 12, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (rank != null)
                SizedBox(
                  width: 34,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '$rank',
                      textAlign: TextAlign.right,
                      style: text.labelSmall?.copyWith(color: palette.inkFaint),
                    ),
                  ),
                ),
              if (rank != null) const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: story.title,
                        style: text.titleMedium,
                        children: [
                          if (host != null)
                            TextSpan(
                              text: '  $host',
                              style: text.bodySmall?.copyWith(
                                fontFamily: Fonts.sans,
                                color: palette.inkFaint,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        Text(Formatting.plural(story.points, 'point'), style: meta),
                        _Dot(color: palette.inkFaint),
                        _CommentsLink(
                          count: story.commentCount,
                          style: meta,
                          onTap: onOpenDiscussion,
                        ),
                        _Dot(color: palette.inkFaint),
                        Text('by ${story.author}', style: meta),
                        _Dot(color: palette.inkFaint),
                        Text(Formatting.storyDate(story.publishedAt, now), style: meta),
                      ],
                    ),
                    if (footer != null) ...[const SizedBox(height: 8), footer!],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text('·', style: TextStyle(color: color, fontSize: 13)),
  );
}

/// "210 comments", underlined on hover, opening the discussion page.
class _CommentsLink extends StatelessWidget {
  const _CommentsLink({required this.count, required this.style, this.onTap});

  final int count;
  final TextStyle? style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = Formatting.plural(count, 'comment');
    if (onTap == null) return Text(label, style: style);
    return Semantics(
      // Its own node, separate from the tile, so it can be reached on its own.
      container: true,
      button: true,
      label: '$label, open the discussion',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(3),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
          child: Text(
            label,
            style: style?.copyWith(
              color: context.palette.ink,
              decoration: TextDecoration.underline,
              decorationColor: context.palette.line,
            ),
          ),
        ),
      ),
    );
  }
}

/// A list of [StoryTile]s as a sliver, for use in a `CustomScrollView`.
class SliverStoryList extends StatelessWidget {
  const SliverStoryList({super.key, required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(itemCount: itemCount, itemBuilder: itemBuilder);
  }
}
