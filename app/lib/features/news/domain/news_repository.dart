import 'story_detail.dart';
import 'story_page.dart';

/// Where stories come from. The interface keeps the screens and controllers
/// independent of the Hacker News API: tests replace it with a fake.
abstract interface class NewsRepository {
  /// A page of the current front page, zero-based.
  Future<StoryPage> frontPage({int page = 0});

  /// A story with its discussion.
  Future<StoryDetail> story(int id);
}
