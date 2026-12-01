import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../news/domain/story.dart';
import '../application/favorites_controller.dart';

/// The bookmark beside each story: marks it as favourite or removes it.
/// Removing can be undone from the message that follows.
class FavoriteButton extends ConsumerWidget {
  const FavoriteButton({super.key, required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isFavorite = ref.watch(isFavoriteProvider(story.id));
    final palette = context.palette;
    return IconButton(
      tooltip: isFavorite ? 'Remove from favourites' : 'Add to favourites',
      isSelected: isFavorite,
      icon: Icon(Icons.bookmark_border_rounded, color: palette.inkMuted),
      selectedIcon: Icon(Icons.bookmark_rounded, color: palette.accent),
      onPressed: () => toggleFavorite(context, ref, story),
    );
  }
}

/// Toggles [story] and confirms with a short message.
Future<void> toggleFavorite(BuildContext context, WidgetRef ref, Story story) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(favoritesControllerProvider.notifier);
  if (controller.contains(story.id)) {
    final removed = await controller.remove(story.id);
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
  } else {
    await controller.add(story);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Saved to favourites')));
  }
}
