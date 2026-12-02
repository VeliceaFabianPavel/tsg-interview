import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../core/network/app_exception.dart';
import '../application/auth_controller.dart';
import '../domain/account.dart';
import 'auth_layout.dart';
import 'credentials_validation.dart';

/// Sign in with email and password, or with a passkey.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    await _attempt(
      () => ref
          .read(authControllerProvider.notifier)
          .signIn(email: _email.text, password: _password.text),
    );
  }

  Future<void> _passkey() => _attempt(ref.read(authControllerProvider.notifier).signInWithPasskey);

  Future<void> _attempt(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      TextInput.finishAutofillContext();
    } on CancelledException {
      // The user closed the passkey prompt: nothing to report.
    } on AppException catch (e) {
      _error = e.message;
    } finally {
      // Never keep a password in memory longer than needed.
      _password.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider).value;
    final notice = auth is SignedOut ? auth.notice : null;
    final palette = context.palette;

    return AuthLayout(
      heading: 'Sign in',
      lead: 'The Hacker News front page, with a place in your calendar for the stories worth your time.',
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                FormMessage(_error!)
              else if (notice != null)
                FormMessage(notice, isError: false),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email, AutofillHints.username],
                autocorrect: false,
                textInputAction: TextInputAction.next,
                maxLength: CredentialsValidation.maxEmailLength,
                decoration: const InputDecoration(labelText: 'Email', counterText: ''),
                validator: CredentialsValidation.email,
              ),
              const SizedBox(height: 14),
              PasswordField(
                controller: _password,
                label: 'Password',
                validator: CredentialsValidation.passwordForSignIn,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: palette.onAccent),
                      )
                    : const Text('Sign in'),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: Divider(color: palette.line)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('or', style: Theme.of(context).textTheme.bodySmall),
                  ),
                  Expanded(child: Divider(color: palette.line)),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _busy ? null : _passkey,
                icon: const Icon(Icons.fingerprint_rounded, size: 22),
                label: const Text('Sign in with a passkey'),
              ),
              const SizedBox(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('New to Dispatch?', style: Theme.of(context).textTheme.bodyMedium),
                  TextButton(
                    onPressed: _busy ? null : () => context.go('/register'),
                    child: const Text('Create an account'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
