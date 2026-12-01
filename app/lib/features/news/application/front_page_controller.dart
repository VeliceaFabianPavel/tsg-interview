import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/providers.dart';
import '../domain/story.dart';
import 'news_providers.dart';

/// How the front page is ordered.
enum StorySort {
  /// The order of the Hacker News front page.
  rank('Front page order'),
  points('Most points'),
  comments('Most comments'),
  newest('Newest');

  const StorySort(this.label);
  final String label;
}

/// A story with its position on the front page.
typedef RankedStory = ({int rank, Story story});

/// Everything the front page screen shows.
@immutable
class FrontPageState {
  const FrontPageState({
    required this.stories,
    required this.loadedPages,
    required this.hasMore,
    required this.fetchedAt,
    this.loadingMore = false,
    this.loadMoreError,
    this.query = '',
    this.sort = StorySort.rank,
  });

  /// Stories in front-page order, across all loaded pages.
  final List<Story> stories;
  final int loadedPages;
  final bool hasMore;
  final DateTime fetchedAt;
  final bool loadingMore;
  final AppException? loadMoreError;

  /// Text typed in the filter field.
  final String query;
  final StorySort sort;

  /// The stories to display: filtered by [query], ordered by [sort], each
  /// keeping its front-page rank.
  List<RankedStory> get visible {
    final needle = query.trim().toLowerCase();
    final ranked = <RankedStory>[
      for (var i = 0; i < stories.length; i++) (rank: i + 1, story: stories[i]),
    ];
    final filtered = needle.isEmpty
        ? ranked
        : ranked.where((r) {
            final s = r.story;
            return s.title.toLowerCase().contains(needle) ||
                s.author.toLowerCase().contains(needle) ||
                (s.host?.contains(needle) ?? false);
          }).toList();
    final int Function(RankedStory, RankedStory)? compare = switch (sort) {
      StorySort.rank => null,
      StorySort.points => (a, b) => b.story.points.compareTo(a.story.points),
      StorySort.comments => (a, b) => b.story.commentCount.compareTo(a.story.commentCount),
      StorySort.newest => (a, b) => b.story.publishedAt.compareTo(a.story.publishedAt),
    };
    if (compare != null) filtered.sort(compare);
    return filtered;
  }

  FrontPageState copyWith({
    List<Story>? stories,
    int? loadedPages,
    bool? hasMore,
    DateTime? fetchedAt,
    bool? loadingMore,
    AppException? Function()? loadMoreError,
    String? query,
    StorySort? sort,
  }) {
    return FrontPageState(
      stories: stories ?? this.stories,
      loadedPages: loadedPages ?? this.loadedPages,
      hasMore: hasMore ?? this.hasMore,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreError: loadMoreError != null ? loadMoreError() : this.loadMoreError,
      query: query ?? this.query,
      sort: sort ?? this.sort,
    );
  }
}

/// Loads the front page, the following pages on demand, and keeps the
/// filter and sort chosen by the user.
class FrontPageController extends AsyncNotifier<FrontPageState> {
  @override
  Future<FrontPageState> build() => _fetchFirstPage();

  Future<FrontPageState> _fetchFirstPage({
    String query = '',
    StorySort sort = StorySort.rank,
  }) async {
    final page = await ref.read(newsRepositoryProvider).frontPage();
    return FrontPageState(
      stories: page.stories,
      loadedPages: 1,
      hasMore: page.hasMore,
      fetchedAt: ref.read(clockProvider).now(),
      query: query,
      sort: sort,
    );
  }

  /// Reloads from the first page. When stories are already on screen and
  /// the reload fails, they stay, and the error is rethrown for the screen
  /// to report.
  Future<void> refresh() async {
    final previous = state.value;
    if (previous == null) {
      state = const AsyncLoading();
      state = await AsyncValue.guard(_fetchFirstPage);
      return;
    }
    final next = await _fetchFirstPage(query: previous.query, sort: previous.sort);
    if (ref.mounted) state = AsyncData(next);
  }

  /// Appends the next page, if there is one.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(current.copyWith(loadingMore: true, loadMoreError: () => null));
    try {
      final page = await ref.read(newsRepositoryProvider).frontPage(page: current.loadedPages);
      if (!ref.mounted) return;
      final known = current.stories.map((s) => s.id).toSet();
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(
          stories: [...current.stories, ...page.stories.where((s) => !known.contains(s.id))],
          loadedPages: current.loadedPages + 1,
          hasMore: page.hasMore,
          loadingMore: false,
        ),
      );
    } on AppException catch (error) {
      if (!ref.mounted) return;
      final latest = state.value ?? current;
      state = AsyncData(latest.copyWith(loadingMore: false, loadMoreError: () => error));
    }
  }

  void setQuery(String query) {
    final current = state.value;
    if (current != null) state = AsyncData(current.copyWith(query: query));
  }

  void setSort(StorySort sort) {
    final current = state.value;
    if (current != null) state = AsyncData(current.copyWith(sort: sort));
  }
}

final frontPageControllerProvider = AsyncNotifierProvider<FrontPageController, FrontPageState>(
  FrontPageController.new,
);
