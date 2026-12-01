import 'package:material_ui/material_ui.dart';

import '../../app/theme/palette.dart';

/// Shown when a list has nothing in it: says why and what to do.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 34, color: context.palette.inkFaint),
          const SizedBox(height: 16),
          Text(title, style: text.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              message,
              style: text.bodyMedium?.copyWith(color: context.palette.inkMuted),
              textAlign: TextAlign.center,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// Shown when loading failed: the message and a way to try again.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'Could not load',
      message: message,
      action: onRetry == null
          ? null
          : OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
    );
  }
}

/// Grey placeholder rows with the shape of story rows, shown while the
/// first page loads. Calmer than a spinner in the middle of the screen.
class StoryListPlaceholder extends StatelessWidget {
  const StoryListPlaceholder({super.key, this.rows = 8});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(color: palette.raised, borderRadius: BorderRadius.circular(3)),
      ),
    );
    return Semantics(
      label: 'Loading stories',
      child: Column(
        children: [
          for (var i = 0; i < rows; i++)
            Container(
              padding: const EdgeInsets.fromLTRB(52, 18, 20, 18),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(i.isEven ? 0.92 : 0.78, 15),
                  const SizedBox(height: 8),
                  bar(i.isEven ? 0.55 : 0.7, 15),
                  const SizedBox(height: 12),
                  bar(0.45, 11),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
