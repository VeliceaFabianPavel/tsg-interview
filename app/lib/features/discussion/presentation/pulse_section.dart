import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/typography.dart';
import '../../../core/time/formatting.dart';
import '../domain/discussion_pulse.dart';
import 'activity_chart.dart';

/// The Discussion Pulse block of the discussion page.
class PulseSection extends StatelessWidget {
  const PulseSection({super.key, required this.pulse, required this.poster});

  final DiscussionPulse pulse;

  /// The username of whoever posted the story.
  final String poster;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = context.palette;
    final muted = text.bodySmall;

    final first = pulse.firstCommentAfter;
    final peak = pulse.peakHour;
    final early = (pulse.shareOfFirstHours(6) * 100).round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            container: true,
            child: Text('Discussion pulse', style: text.titleLarge),
          ),
          const SizedBox(height: 4),
          Text('The shape of the conversation, read from the whole comment tree.', style: muted),
          const SizedBox(height: 16),
          _Figures(
            figures: [
              (
                Formatting.count(pulse.commentCount),
                pulse.commentCount == 1 ? 'comment' : 'comments',
              ),
              (
                Formatting.count(pulse.participantCount),
                pulse.participantCount == 1 ? 'person' : 'people',
              ),
              ('${pulse.maxDepth}', pulse.maxDepth == 1 ? 'level deep' : 'levels deep'),
              (
                pulse.pointsPerHour.toStringAsFixed(pulse.pointsPerHour < 10 ? 1 : 0),
                'points per hour',
              ),
            ],
          ),
          if (pulse.commentCount > 0) ...[
            const SizedBox(height: 22),
            Text('Comments per hour after posting', style: text.titleSmall),
            const SizedBox(height: 10),
            ActivityChart(hourly: pulse.hourly),
            const SizedBox(height: 10),
            Text(
              [
                if (first != null) 'First comment after ${_duration(first)}.',
                if (peak != null)
                  'Busiest in hour ${peak + 1}, with ${pulse.hourly[peak]} comments.',
                if (early > 0) '$early % of the first day\'s comments came in the first six hours.',
                if (pulse.afterFirstDay > 0)
                  '${Formatting.plural(pulse.afterFirstDay, 'comment')} came later.',
              ].join(' '),
              style: muted,
            ),
            const SizedBox(height: 22),
            Text('Most active', style: text.titleSmall),
            const SizedBox(height: 8),
            for (final p in pulse.topParticipants)
              _ParticipantRow(
                author: p.author,
                comments: p.comments,
                max: pulse.topParticipants.first.comments,
                isPoster: p.author == poster,
              ),
            const SizedBox(height: 8),
            Text(
              pulse.posterComments == 0
                  ? '$poster, who posted the story, has not commented.'
                  : '$poster, who posted the story, wrote ${Formatting.plural(pulse.posterComments, 'comment')}.',
              style: muted,
            ),
            if (pulse.liveliestThreads.isNotEmpty) ...[
              const SizedBox(height: 22),
              Text('Liveliest threads', style: text.titleSmall),
              const SizedBox(height: 8),
              for (final t in pulse.liveliestThreads)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: palette.accent, width: 2)),
                    color: palette.surface,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${t.author} · ${Formatting.plural(t.replies, 'reply', 'replies')}, ${t.depth} ${t.depth == 1 ? 'level' : 'levels'}',
                        style: muted?.copyWith(color: palette.ink, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(t.preview, style: muted, maxLines: 3, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  static String _duration(Duration d) {
    if (d.inMinutes < 1) return 'less than a minute';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    return '${d.inHours} h ${d.inMinutes % 60} min';
  }
}

/// Four figures on a hairline grid.
class _Figures extends StatelessWidget {
  const _Figures({required this.figures});

  final List<(String, String)> figures;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    Widget cell((String, String) f, {required bool right, required bool bottom}) => Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        border: Border(
          right: right ? BorderSide(color: palette.line) : BorderSide.none,
          bottom: bottom ? BorderSide(color: palette.line) : BorderSide.none,
        ),
      ),
      // Read as one phrase ("38 comments"); otherwise a screen reader
      // reads the grid row by row and the numbers lose their labels.
      child: Semantics(
        label: '${f.$1} ${f.$2}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              f.$1,
              style: TextStyle(
                fontFamily: Fonts.mono,
                fontSize: 22,
                color: palette.ink,
                height: 1.2,
              ),
            ),
            Text(f.$2, style: text.bodySmall),
          ],
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(6),
        color: palette.surface,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: cell(figures[0], right: true, bottom: true)),
              Expanded(child: cell(figures[1], right: false, bottom: true)),
            ],
          ),
          Row(
            children: [
              Expanded(child: cell(figures[2], right: true, bottom: false)),
              Expanded(child: cell(figures[3], right: false, bottom: false)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.author,
    required this.comments,
    required this.max,
    required this.isPoster,
  });

  final String author;
  final int comments;
  final int max;
  final bool isPoster;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: palette.ink);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              isPoster ? '$author (poster)' : author,
              style: style,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 6,
                  width: constraints.maxWidth * (max == 0 ? 0 : comments / max),
                  decoration: BoxDecoration(
                    color: isPoster ? palette.accent : palette.inkFaint.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$comments',
              textAlign: TextAlign.right,
              style: style?.copyWith(fontFamily: Fonts.mono),
            ),
          ),
        ],
      ),
    );
  }
}
