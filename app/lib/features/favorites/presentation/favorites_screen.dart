import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../core/providers.dart';
import '../../../core/time/formatting.dart';
import '../../../shared/open_link.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/story_tile.dart';
import '../../calendar/application/calendar_export.dart';
import '../../calendar/domain/calendar_entry.dart';
import '../../calendar/domain/local_zone.dart';
import '../../calendar/presentation/calendar_export_sheet.dart';
import '../../news/application/news_providers.dart';
import '../application/favorites_controller.dart';
import '../domain/favorite.dart';

/// The separate page of favourites the brief asks for.
///
/// Each favourite is drawn at once from its saved copy, then refreshed from
/// `items/:id`. From here a favourite can be opened in the browser, removed
/// (button or swipe, with undo) and added to the calendar, alone or with
/// all the others.
class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(favoritesControllerProvider);
    final count = favorites.length;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: PageHeader(
                title: 'Favourites',
                subtitle: count == 0
                    ? 'Stories you save appear here'
                    : '${Formatting.plural(count, 'story', 'stories')} · kept on this device',
                actions: [if (count > 0) _MoreMenu(count: count)],
                bottom: count == 0
                    ? null
                    : SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () =>
                              exportToCalendar(context, [for (final f in favorites) f.story]),
                          icon: const Icon(Icons.event_outlined, size: 20),
                          label: const Text('Add all to calendar'),
                        ),
                      ),
              ),
            ),
            if (count == 0)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.bookmark_border_rounded,
                  title: 'No favourites yet',
                  message: 'Select the bookmark next to a story on the front page to keep it here and add it to your calendar.',
                  action: OutlinedButton(
                    onPressed: () => context.go('/front'),
                    child: const Text('Go to the front page'),
                  ),
                ),
              )
            else ...[
              SliverStoryList(
                itemCount: count,
                itemBuilder: (context, i) =>
                    _FavoriteTile(key: ValueKey(favorites[i].id), favorite: favorites[i]),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ],
        ),
      ),
    );
  }
}

class _FavoriteTile extends ConsumerWidget {
  const _FavoriteTile({super.key, required this.favorite});

  final Favorite favorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(storyDetailProvider(favorite.id));
    // Keep the saved copy up to date with the fresh numbers.
    ref.listen(storyDetailProvider(favorite.id), (_, next) {
      final fresh = next.value?.story;
      if (fresh != null) {
        ref.read(favoritesControllerProvider.notifier).updateSnapshot(fresh);
      }
    });

    final story = detail.value?.story ?? favorite.story;
    final slot = const CalendarEntryBuilder(zone: SystemLocalZone()).build(story).slot;
    final exported = ref.watch(exportedStoriesProvider.select((m) => m.containsKey(story.id)));
    final palette = context.palette;
    final small = Theme.of(context).textTheme.bodySmall;

    Future<void> remove() async {
      final messenger = ScaffoldMessenger.of(context);
      final controller = ref.read(favoritesControllerProvider.notifier);
      final removed = await controller.remove(favorite.id);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Removed from favourites'),
            action: removed == null
                ? null
                : SnackBarAction(label: 'Undo', onPressed: () => controller.restore(removed)),
          ),
        );
    }

    return Dismissible(
      key: ValueKey('dismiss-${favorite.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => remove(),
      background: Container(
        color: palette.dangerWash,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline_rounded, color: palette.danger),
      ),
      child: StoryTile(
        story: story,
        now: ref.watch(clockProvider).now(),
        onOpen: () => openExternal(context, story.link),
        onOpenDiscussion: () => context.push('/story/${story.id}', extra: story),
        trailing: IconButton(
          tooltip: 'Remove from favourites',
          icon: Icon(Icons.delete_outline_rounded, color: palette.inkMuted),
          onPressed: remove,
        ),
        footer: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Icon(
              exported ? Icons.event_available_outlined : Icons.event_outlined,
              size: 15,
              color: exported ? palette.success : palette.inkMuted,
            ),
            Text(
              '${Formatting.shortDay(slot.day)}, '
              '${Formatting.hour(slot.window.startHour)}–${Formatting.hour(slot.window.endHour)}'
              '${exported ? ' · in your calendar' : ''}',
              style: small?.copyWith(color: exported ? palette.success : palette.inkMuted),
            ),
            Semantics(
              // Its own node, separate from the tile.
              container: true,
              button: true,
              label: 'Add "${story.title}" to the calendar',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => exportToCalendar(context, [story]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    exported ? 'Add again' : 'Add to calendar',
                    style: small?.copyWith(color: palette.accent, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            if (detail.hasError)
              Text('· saved copy, could not refresh', style: small?.copyWith(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _MoreMenu extends ConsumerWidget {
  const _MoreMenu({required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (_) async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Remove all favourites?'),
            content: Text(
              'The ${Formatting.plural(count, 'story', 'stories')} will be removed from this list. Events already in your calendar stay there.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Remove all'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await ref.read(favoritesControllerProvider.notifier).clear();
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'clear', child: Text('Remove all favourites')),
      ],
    );
  }
}
