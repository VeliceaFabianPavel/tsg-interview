import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../news/domain/story.dart';
import '../data/favorites_store.dart';
import '../domain/favorite.dart';

/// The favourites store of the signed-in account, or `null` when nobody is
/// signed in.
final favoritesStoreProvider = Provider<FavoritesStore?>((ref) {
  final accountId = ref.watch(currentUserProvider.select((u) => u?.id));
  if (accountId == null) return null;
  return FavoritesStore(ref.watch(preferencesProvider), accountId: accountId);
});

/// The favourites of the signed-in account, most recently saved first.
///
/// Every change is applied to the state at once (the interface reacts
/// immediately) and then written to `shared_preferences`.
class FavoritesController extends Notifier<List<Favorite>> {
  @override
  List<Favorite> build() => ref.watch(favoritesStoreProvider)?.read() ?? const [];

  FavoritesStore? get _store => ref.read(favoritesStoreProvider);

  bool contains(int storyId) => state.any((f) => f.id == storyId);

  /// Marks [story] as favourite, or removes it if it already is one.
  /// Returns `true` when the story is a favourite afterwards.
  Future<bool> toggle(Story story) async {
    if (contains(story.id)) {
      await remove(story.id);
      return false;
    }
    await add(story);
    return true;
  }

  Future<void> add(Story story) async {
    if (contains(story.id)) return;
    final now = ref.read(clockProvider).now().toUtc();
    await _save([Favorite(story: story, savedAt: now), ...state]);
  }

  /// Removes a favourite and returns it, so the screen can offer "Undo".
  Future<Favorite?> remove(int storyId) async {
    final index = state.indexWhere((f) => f.id == storyId);
    if (index < 0) return null;
    final removed = state[index];
    await _save([...state]..removeAt(index));
    return removed;
  }

  /// Puts back a favourite removed with [remove], at its original place.
  Future<void> restore(Favorite favorite) async {
    if (contains(favorite.id)) return;
    await _save([...state, favorite]..sort((a, b) => b.savedAt.compareTo(a.savedAt)));
  }

  /// Updates the stored snapshot with fresher numbers from `items/:id`.
  Future<void> updateSnapshot(Story fresh) async {
    final index = state.indexWhere((f) => f.id == fresh.id);
    if (index < 0) return;
    final current = state[index].story;
    final merged = current.copyWith(
      title: fresh.title,
      points: fresh.points,
      commentCount: fresh.commentCount,
    );
    if (merged == current) return;
    final next = [...state];
    next[index] = state[index].withStory(merged);
    await _save(next);
  }

  Future<void> clear() => _save(const []);

  Future<void> _save(List<Favorite> next) async {
    final store = _store;
    if (store == null) return;
    state = List.unmodifiable(next);
    await store.write(next);
  }
}

final favoritesControllerProvider = NotifierProvider<FavoritesController, List<Favorite>>(
  FavoritesController.new,
);

/// Whether one story is a favourite. Rebuilds only the widgets showing
/// that story when the list changes.
final isFavoriteProvider = Provider.family<bool, int>(
  (ref, storyId) =>
      ref.watch(favoritesControllerProvider.select((list) => list.any((f) => f.id == storyId))),
);
