import 'package:flutter/foundation.dart';

import 'story.dart';

/// One page of the front page, as the search API returns it.
@immutable
class StoryPage {
  const StoryPage({required this.stories, required this.page, required this.pageCount});

  final List<Story> stories;

  /// Zero-based index of this page.
  final int page;

  /// How many pages the API has for this query.
  final int pageCount;

  bool get hasMore => page + 1 < pageCount;
}
