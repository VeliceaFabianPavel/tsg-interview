import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/hn_news_repository.dart';
import '../domain/news_repository.dart';
import '../domain/story_detail.dart';

final newsRepositoryProvider = Provider<NewsRepository>(
  (ref) => HnNewsRepository(
    ref.watch(publicHttpProvider),
    baseUrl: ref.watch(appConfigProvider).newsApiBaseUrl,
  ),
);

/// A story with its discussion (`items/:id`). Used by the discussion page
/// and, for each favourite, by the favourites page.
///
/// The result is kept for a few minutes after the last screen stops using
/// it, so going back and forth does not download large threads again.
final storyDetailProvider = FutureProvider.autoDispose.family<StoryDetail, int>((ref, id) async {
  final link = ref.keepAlive();
  Timer? expiry;
  ref.onCancel(() => expiry = Timer(const Duration(minutes: 5), link.close));
  ref.onResume(() => expiry?.cancel());
  ref.onDispose(() => expiry?.cancel());
  return ref.watch(newsRepositoryProvider).story(id);
});
