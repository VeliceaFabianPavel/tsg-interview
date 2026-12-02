import 'package:go_router/go_router.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/widgets/wordmark.dart';
import 'theme/palette.dart';
import 'theme/typography.dart';

/// The frame around the three main pages: front page, favourites and
/// account.
///
/// * Narrow windows (phones): a navigation bar at the bottom.
/// * Wide windows (tablets, the web build on a desktop): a column on the
///   left with the wordmark and the three pages, and the content kept to a
///   readable width instead of stretching across the screen.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const maxContentWidth = 760.0;

  /// From this window width on, the side navigation replaces the bar.
  static const wideLayoutFrom = 1000.0;

  static const _destinations = [
    (icon: Icons.article_outlined, selected: Icons.article, label: 'Front page'),
    (icon: Icons.bookmark_border_rounded, selected: Icons.bookmark_rounded, label: 'Favourites'),
    (icon: Icons.person_outline_rounded, selected: Icons.person_rounded, label: 'Account'),
  ];

  void _select(int index) => shell.goBranch(index, initialLocation: index == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutFrom;
    final content = ColoredBox(
      color: palette.paper,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxContentWidth),
          child: shell,
        ),
      ),
    );

    if (wide) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SideNavigation(selected: shell.currentIndex, onSelect: _select),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      body: content,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.line)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: _select,
          destinations: [
            for (final d in _destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selected),
                label: d.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// The wide-window navigation: wordmark on top, then one row per page.
/// The current page is marked by the accent rule and the ink colour.
class _SideNavigation extends StatelessWidget {
  const _SideNavigation({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(right: BorderSide(color: palette.line)),
      ),
      padding: const EdgeInsets.fromLTRB(0, 28, 0, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.only(left: 28, bottom: 28), child: Wordmark(size: 22)),
          Semantics(
            container: true,
            explicitChildNodes: true,
            role: SemanticsRole.tabBar,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, d) in HomeShell._destinations.indexed)
                  _SideItem(
                    icon: i == selected ? d.selected : d.icon,
                    label: d.label,
                    selected: i == selected,
                    onTap: () => onSelect(i),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = selected ? palette.ink : palette.inkMuted;
    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.only(left: 24, right: 16),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: selected ? palette.accent : Colors.transparent, width: 4),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 21, color: selected ? palette.accent : palette.inkMuted),
              const SizedBox(width: 14),
              Text(
                label,
                style: TextStyle(
                  fontFamily: Fonts.sans,
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
