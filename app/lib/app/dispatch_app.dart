import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/settings/theme_mode_controller.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// The root widget: themes, router and the user's light/dark choice.
class DispatchApp extends ConsumerWidget {
  const DispatchApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Dispatch',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => _CenteredSnackBars(child: child!),
    );
  }
}

/// On wide windows, snackbars float as a centred card instead of a bar
/// across the whole screen.
class _CenteredSnackBars extends StatelessWidget {
  const _CenteredSnackBars({required this.child});

  final Widget child;
  static const _width = 520.0;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < _width + 120) return child;
    final theme = Theme.of(context);
    final side = (width - _width) / 2;
    return Theme(
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          insetPadding: EdgeInsets.fromLTRB(side, 0, side, 24),
        ),
      ),
      child: child,
    );
  }
}
