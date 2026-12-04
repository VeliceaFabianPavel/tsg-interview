import 'dart:convert';

import 'package:dispatch/features/favorites/data/favorites_store.dart';
import 'package:dispatch/features/favorites/domain/favorite.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  Favorite fav(int id, {int minute = 0}) => Favorite(
    story: story(id: id, title: 'Story $id'),
    savedAt: DateTime.utc(2026, 12, 4, 9, minute),
  );

  test('round-trips favourites, most recently saved first', () async {
    final store = FavoritesStore(await memoryPreferences(), accountId: 'u1');
    await store.write([fav(1, minute: 1), fav(2, minute: 5), fav(3, minute: 3)]);
    expect(store.read().map((f) => f.id), [2, 3, 1]);
    expect(store.read().first, fav(2, minute: 5));
  });

  test('keeps each account apart', () async {
    final prefs = await memoryPreferences();
    final ana = FavoritesStore(prefs, accountId: 'ana');
    final ion = FavoritesStore(prefs, accountId: 'ion');
    await ana.write([fav(1)]);
    expect(ana.key, 'dispatch.v1.ana.favorites');
    expect(ion.read(), isEmpty);
  });

  test('survives damaged data without throwing', () async {
    for (final raw in [
      'not json',
      '[]',
      jsonEncode({'v': 99, 'items': <Object>[]}),
      jsonEncode({'v': 1, 'items': 'nope'}),
    ]) {
      final store = FavoritesStore(
        await memoryPreferences({'dispatch.v1.u.favorites': raw}),
        accountId: 'u',
      );
      expect(store.read(), isEmpty, reason: raw);
    }
  });

  test('skips damaged and duplicate entries, keeps the rest', () async {
    final good = fav(1).toJson();
    final store = FavoritesStore(
      await memoryPreferences({
        'dispatch.v1.u.favorites': jsonEncode({
          'v': 1,
          'items': [
            good,
            good,
            {'story': 'x'},
            42,
            fav(2).toJson(),
          ],
        }),
      }),
      accountId: 'u',
    );
    expect(store.read().map((f) => f.id).toSet(), {1, 2});
    expect(store.read(), hasLength(2));
  });

  test('refuses an unsafe link stored by an older version', () async {
    final json = fav(1).toJson();
    (json['story']! as Map<String, Object?>)['url'] = 'javascript:alert(1)';
    final store = FavoritesStore(
      await memoryPreferences({
        'dispatch.v1.u.favorites': jsonEncode({
          'v': 1,
          'items': [json],
        }),
      }),
      accountId: 'u',
    );
    expect(store.read().single.story.url, isNull);
  });

  test('caps the list at ${FavoritesStore.maxFavorites}', () async {
    final store = FavoritesStore(await memoryPreferences(), accountId: 'u');
    await store.write([for (var i = 0; i < FavoritesStore.maxFavorites + 20; i++) fav(i)]);
    expect(store.read(), hasLength(FavoritesStore.maxFavorites));
  });

  test('clear removes everything', () async {
    final store = FavoritesStore(await memoryPreferences(), accountId: 'u');
    await store.write([fav(1)]);
    await store.clear();
    expect(store.read(), isEmpty);
  });
}
