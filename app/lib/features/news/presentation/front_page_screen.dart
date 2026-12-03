import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/providers.dart';
import '../../../shared/open_link.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/story_tile.dart';
import '../../favorites/presentation/favorite_button.dart';
import '../application/front_page_controller.dart';
import '../domain/story.dart';

/// The first page of the app: the Hacker News front page.
///
/// Selecting a story opens its link in the external browser; the comment
/// count opens the discussion page; the bookmark marks it as favourite.
class FrontPageScreen extends ConsumerStatefulWidget {
  const FrontPageScreen({super.key});

  @override
  ConsumerState<FrontPageScreen> createState() => _FrontPageScreenState();
}

class _FrontPageScreenState extends ConsumerState<FrontPageScreen> {
  final _scroll = ScrollController();
  final _filter = TextEditingController();
  var _filterOpen = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (_scroll.position.extentAfter < 600) {
      ref.read(frontPageControllerProvider.notifier).loadMore();
    }
  }

  Future<void> _refresh() async {
    try {
      await ref.read(frontPageControllerProvider.notifier).refresh();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _toggleFilter() {
    setState(() => _filterOpen = !_filterOpen);
    if (!_filterOpen) {
      _filter.clear();
      ref.read(frontPageControllerProvider.notifier).setQuery('');
    }
  }

  void _openDiscussion(Story story) => context.push('/story/${story.id}', extra: story);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(frontPageControllerProvider);
    final data = async.value;
    final now = ref.watch(clockProvider).now();

    final String subtitle;
    if (data == null) {
      subtitle = 'Hacker News';
    } else if (data.query.trim().isNotEmpty) {
      // While filtering, say how much of the page is left.
      subtitle = 'Hacker News · ${data.visible.length} of ${data.stories.length} stories';
    } else {
      subtitle =
          'Hacker News · ${data.stories.length} stories · updated ${DateFormat.Hm().format(data.fetchedAt)}';
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: context.palette.accent,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: PageHeader(
                  title: 'Front page',
                  subtitle: subtitle,
                  actions: [
                    IconButton(
                      tooltip: _filterOpen ? 'Close filter' : 'Filter stories',
                      onPressed: data == null ? null : _toggleFilter,
                      icon: Icon(_filterOpen ? Icons.close_rounded : Icons.search_rounded),
                    ),
                    _SortMenu(
                      value: data?.sort ?? StorySort.rank,
                      enabled: data != null,
                      onSelected: ref.read(frontPageControllerProvider.notifier).setSort,
                    ),
                  ],
                  bottom: _filterOpen
                      ? TextField(
                          controller: _filter,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          maxLength: 80,
                          decoration: const InputDecoration(
                            hintText: 'Title, author or site',
                            prefixIcon: Icon(Icons.search_rounded, size: 20),
                            counterText: '',
                            isDense: true,
                          ),
                          onChanged: ref.read(frontPageControllerProvider.notifier).setQuery,
                        )
                      : null,
                ),
              ),
              ...switch (async) {
                AsyncData(:final value) => _stories(value, now),
                AsyncError(:final error) when data == null => [
                  SliverToBoxAdapter(
                    child: ErrorState(
                      message: describeError(error),
                      onRetry: () => ref.invalidate(frontPageControllerProvider),
                    ),
                  ),
                ],
                _ when data != null => _stories(data, now),
                _ => [const SliverToBoxAdapter(child: StoryListPlaceholder())],
              },
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _stories(FrontPageState state, DateTime now) {
    final visible = state.visible;
    if (visible.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: state.stories.isEmpty
              ? const EmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'The front page is empty',
                  message: 'Hacker News returned no stories. Pull down to try again.',
                )
              : EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching stories',
                  message: 'No story on the front page matches "${state.query.trim()}".',
                ),
        ),
      ];
    }
    return [
      SliverStoryList(
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final (:rank, :story) = visible[index];
          return StoryTile(
            key: ValueKey(story.id),
            story: story,
            rank: rank,
            now: now,
            onOpen: () => openExternal(context, story.link),
            onOpenDiscussion: () => _openDiscussion(story),
            trailing: FavoriteButton(story: story),
          );
        },
      ),
      SliverToBoxAdapter(child: _ListFooter(state: state)),
    ];
  }
}

class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.value, required this.enabled, required this.onSelected});

  final StorySort value;
  final bool enabled;
  final ValueChanged<StorySort> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<StorySort>(
      tooltip: 'Sort stories',
      enabled: enabled,
      initialValue: value,
      icon: const Icon(Icons.sort_rounded),
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final sort in StorySort.values)
          CheckedPopupMenuItem(value: sort, checked: sort == value, child: Text(sort.label)),
      ],
    );
  }
}

/// Below the last story: loading the next page, its error, or the end.
class _ListFooter extends ConsumerWidget {
  const _ListFooter({required this.state});

  final FrontPageState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: context.palette.inkMuted);
    final Widget child;
    if (state.loadingMore) {
      child = const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (state.loadMoreError != null) {
      child = Column(
        children: [
          Text(state.loadMoreError!.message, style: muted, textAlign: TextAlign.center),
          TextButton(
            onPressed: ref.read(frontPageControllerProvider.notifier).loadMore,
            child: const Text('Load more stories'),
          ),
        ],
      );
    } else if (state.hasMore && state.query.isEmpty) {
      child = TextButton(
        onPressed: ref.read(frontPageControllerProvider.notifier).loadMore,
        child: const Text('Load more stories'),
      );
    } else {
      child = Text('End of the front page', style: muted);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Center(child: child),
    );
  }
}
