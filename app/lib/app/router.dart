import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/application/auth_controller.dart';
import '../features/auth/domain/account.dart';
import '../features/auth/presentation/account_screen.dart';
import '../shared/widgets/wordmark.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/discussion/presentation/discussion_screen.dart';
import '../features/favorites/presentation/favorites_screen.dart';
import '../features/news/domain/story.dart';
import '../features/news/presentation/front_page_screen.dart';
import 'home_shell.dart';

/// The routes of the app.
///
/// | Path          | Screen                                   |
/// |---------------|------------------------------------------|
/// | `/sign-in`    | Sign in (password or passkey)            |
/// | `/register`   | Create an account                        |
/// | `/front`      | Front page (tab 1)                       |
/// | `/favorites`  | Favourites (tab 2)                       |
/// | `/account`    | Account (tab 3)                          |
/// | `/story/:id`  | Discussion page with Discussion Pulse    |
///
/// Every route except the two sign-in screens requires a signed-in user;
/// the redirect sends everyone else to `/sign-in`, and signed-in users
/// away from it.
final routerProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier<AsyncValue<AuthState>>(ref.read(authControllerProvider));
  ref
    ..listen(authControllerProvider, (_, next) => auth.value = next)
    ..onDispose(auth.dispose);

  final router = GoRouter(
    initialLocation: '/front',
    refreshListenable: auth,
    redirect: (context, state) {
      final value = auth.value;
      final location = state.matchedLocation;
      final onAuthScreen = location == '/sign-in' || location == '/register';
      if (!value.hasValue) {
        return location == '/loading' ? null : '/loading';
      }
      final signedIn = value.value is SignedIn;
      if (!signedIn) return onAuthScreen ? null : '/sign-in';
      if (onAuthScreen || location == '/loading') return '/front';
      return null;
    },
    routes: [
      GoRoute(path: '/loading', builder: (_, _) => const _LaunchScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/front', builder: (_, _) => const FrontPageScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/favorites', builder: (_, _) => const FavoritesScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/account', builder: (_, _) => const AccountScreen())],
          ),
        ],
      ),
      GoRoute(
        path: '/story/:id',
        redirect: (_, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          return id == null || id <= 0 ? '/front' : null;
        },
        builder: (_, state) {
          final extra = state.extra;
          return DiscussionScreen(
            storyId: int.parse(state.pathParameters['id']!),
            preview: extra is Story ? extra : null,
          );
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Shown for the moment it takes to restore the previous session.
class _LaunchScreen extends StatelessWidget {
  const _LaunchScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: Wordmark()));
}
