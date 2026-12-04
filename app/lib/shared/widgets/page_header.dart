import 'package:material_ui/material_ui.dart';

import '../../app/theme/palette.dart';

/// The heading at the top of each main screen: a serif title, a line of
/// context under it, and optional actions on the right.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// A row under the heading: filters, a primary action ...
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  container: true,
                  child: Text(title, style: text.headlineMedium),
                ),
              ),
              ...actions,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: text.bodySmall?.copyWith(color: context.palette.inkMuted)),
          ],
          if (bottom != null) ...[
            const SizedBox(height: 14),
            Padding(padding: const EdgeInsets.only(right: 8), child: bottom),
          ],
        ],
      ),
    );
  }
}
