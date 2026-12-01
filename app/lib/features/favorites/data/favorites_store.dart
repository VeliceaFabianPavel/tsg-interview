import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/favorite.dart';

/// Persists favourites with `shared_preferences`, as the brief requires.
///
/// * Each account has its own list: the key contains the account id, so
///   two people sharing a device never see each other's favourites.
/// * The value is one JSON document with a schema version, so a future
///   format can migrate old data instead of misreading it.
/// * Reading is forgiving: a damaged document or entry is skipped, never
///   thrown, so a corrupted preference cannot lock the user out of the app.
/// * The list is capped at [maxFavorites] to bound the size of the file.
class FavoritesStore {
  FavoritesStore(this._prefs, {required String accountId})
    : key = 'dispatch.v1.$accountId.favorites';

  static const schemaVersion = 1;
  static const maxFavorites = 500;

  final SharedPreferencesWithCache _prefs;

  /// The preference key, e.g. `dispatch.v1.<account id>.favorites`.
  final String key;

  /// The favourites, most recently saved first.
  List<Favorite> read() {
    final raw = _prefs.getString(key);
    if (raw == null) return const [];
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic> || json['v'] != schemaVersion) {
        return const [];
      }
      final items = json['items'];
      if (items is! List) return const [];
      final seen = <int>{};
      return [
        for (final item in items)
          if (Favorite.tryFromJson(item) case final favorite?)
            if (seen.add(favorite.id)) favorite,
      ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    } on FormatException {
      return const [];
    }
  }

  Future<void> write(List<Favorite> favorites) {
    final capped = favorites.take(maxFavorites).toList();
    return _prefs.setString(
      key,
      jsonEncode({
        'v': schemaVersion,
        'items': [for (final f in capped) f.toJson()],
      }),
    );
  }

  Future<void> clear() => _prefs.remove(key);
}
