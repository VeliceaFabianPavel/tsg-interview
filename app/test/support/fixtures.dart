import 'package:dispatch/features/news/domain/story.dart';
import 'package:dispatch/features/news/domain/story_detail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A story with sensible defaults; override what the test is about.
Story story({
  int id = 1,
  String title = 'A story',
  String? url = 'https://example.com/a',
  String author = 'ana',
  DateTime? publishedAt,
  int points = 10,
  int comments = 0,
}) => Story(
  id: id,
  title: title,
  url: url == null ? null : Uri.parse(url),
  author: author,
  publishedAt: publishedAt ?? DateTime.utc(2026, 12, 4, 8),
  points: points,
  commentCount: comments,
);

var _commentIds = 1000;

/// A comment, [minutes] after [DateTime.utc(2026, 12, 4, 8)].
Comment comment(
  String? author, {
  int minutes = 30,
  String? html = '<p>Text',
  List<Comment> replies = const [],
}) => Comment(
  id: _commentIds++,
  author: author,
  html: author == null ? null : html,
  publishedAt: DateTime.utc(2026, 12, 4, 8).add(Duration(minutes: minutes)),
  replies: replies,
);

/// Preferences backed by memory, as on a fresh install.
Future<SharedPreferencesWithCache> memoryPreferences([Map<String, Object> data = const {}]) async {
  SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData(Map.of(data));
  return SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions());
}
