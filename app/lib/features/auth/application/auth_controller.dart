import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/providers.dart';
import '../data/auth_api.dart';
import '../data/auth_repository.dart';
import '../data/passkey_service.dart';
import '../data/refresh_token_store.dart';
import '../domain/account.dart';

final refreshTokenStoreProvider = Provider<RefreshTokenStore>(
  (ref) =>
      kIsWeb ? CookieRefreshTokenStore(ref.watch(preferencesProvider)) : SecureRefreshTokenStore(),
);

final passkeyServiceProvider = Provider<PasskeyService>((ref) => PasskeyService());

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final clock = ref.watch(clockProvider);
  return AuthRepository(
    api: AuthApi(
      ref.watch(accountHttpProvider),
      baseUrl: ref.watch(appConfigProvider).accountApiBaseUrl,
      isWeb: kIsWeb,
      now: clock.now,
    ),
    tokens: ref.watch(refreshTokenStoreProvider),
    passkeys: ref.watch(passkeyServiceProvider),
    clock: clock,
  );
});

/// Who is signed in. The router listens to it to decide between the
/// sign-in screens and the rest of the app.
class AuthController extends AsyncNotifier<AuthState> {
  static const sessionEndedNotice = 'Your session has ended. Please sign in again.';

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  Future<AuthState> build() async {
    final repo = ref.watch(authRepositoryProvider);
    repo.onSessionEnded = (notice) {
      if (ref.mounted) state = AsyncData(SignedOut(notice: notice));
    };
    try {
      final restored = await repo.restore();
      final user = restored.user;
      if (user != null) return SignedIn(user);
      return SignedOut(notice: restored.ended ? sessionEndedNotice : null);
    } on AppException {
      // Offline at launch, or the server is down: show the sign-in screen
      // rather than an error page; the user can try again from there.
      return const SignedOut(notice: 'The account server could not be reached.');
    }
  }

  Future<void> signIn({required String email, required String password}) =>
      _run(() => _repo.signIn(email: email, password: password));

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
  }) => _run(() => _repo.register(email: email, password: password, displayName: displayName));

  Future<void> signInWithPasskey() => _run(_repo.signInWithPasskey);

  Future<void> signOut({bool everywhere = false}) async {
    await _repo.signOut(everywhere: everywhere);
    if (ref.mounted) state = const AsyncData(SignedOut());
  }

  /// Runs a sign-in. Errors are rethrown for the form to show; the state
  /// stays [SignedOut] meanwhile so the form is not replaced by a spinner.
  Future<void> _run(Future<User> Function() action) async {
    final user = await action();
    if (ref.mounted) state = AsyncData(SignedIn(user));
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(AuthController.new);

/// The signed-in user, or `null`.
final currentUserProvider = Provider<User?>((ref) {
  final state = ref.watch(authControllerProvider).value;
  return state is SignedIn ? state.user : null;
});

/// The account page: profile and passkeys.
class AccountController extends AsyncNotifier<Account> {
  @override
  Future<Account> build() {
    // Reload whenever the signed-in user changes.
    ref.watch(currentUserProvider.select((u) => u?.id));
    return ref.read(authRepositoryProvider).account();
  }

  Future<PasskeyInfo> addPasskey(String name) async {
    final passkey = await ref.read(authRepositoryProvider).addPasskey(name: name);
    ref.invalidateSelf();
    return passkey;
  }

  Future<void> deletePasskey(String id) async {
    await ref.read(authRepositoryProvider).deletePasskey(id);
    ref.invalidateSelf();
  }
}

final accountControllerProvider = AsyncNotifierProvider<AccountController, Account>(
  AccountController.new,
);
