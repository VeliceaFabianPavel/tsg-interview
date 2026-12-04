import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/time/formatting.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../settings/theme_mode_controller.dart';
import '../application/auth_controller.dart';
import '../domain/account.dart';

/// The account page: profile, passkeys, appearance and sessions.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final account = ref.watch(accountControllerProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            PageHeader(title: 'Account', subtitle: user?.email),
            _Section(
              title: 'Profile',
              child: user == null
                  ? const SizedBox.shrink()
                  : Column(
                      children: [
                        _Field(label: 'Name', value: user.displayName),
                        _Field(label: 'Email', value: user.email),
                        _Field(
                          label: 'Member since',
                          value: Formatting.shortDate(user.createdAt.toLocal()),
                        ),
                      ],
                    ),
            ),
            _Section(
              title: 'Passkeys',
              description:
                  'A passkey signs you in with your fingerprint, face or screen lock instead of your password. '
                  'It stays on your device or in your password manager, and it cannot be phished or guessed.',
              child: switch (account) {
                AsyncData(:final value) => _PasskeyList(passkeys: value.passkeys),
                AsyncError(:final error) => ErrorState(
                  message: describeError(error),
                  onRetry: () => ref.invalidate(accountControllerProvider),
                ),
                _ => const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              },
            ),
            const _Section(title: 'Appearance', child: _ThemeChoice()),
            _Section(
              title: 'Sessions',
              description:
                  'Signing out on all devices also ends sessions on lost or stolen phones.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton(
                    onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
                    child: const Text('Sign out'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: context.palette.danger),
                    onPressed: () => _confirmSignOutEverywhere(context, ref),
                    child: const Text('Sign out on all devices'),
                  ),
                ],
              ),
            ),
            const _Section(
              title: 'About',
              description:
                  'Dispatch 1.0. Stories come from the Hacker News API by Algolia. '
                  'Favourites and calendar exports stay on this device; the account server only knows your name, your email and your passkeys.',
              child: SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOutEverywhere(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out on all devices?'),
        content: const Text('Every session of your account ends, including this one.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out everywhere'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut(everywhere: true);
    }
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.description});

  final String title;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.palette.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, container: true, child: Text(title, style: text.titleLarge)),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(description!, style: text.bodySmall),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: text.bodySmall)),
          Expanded(child: Text(value, style: text.bodyMedium)),
        ],
      ),
    );
  }
}

class _PasskeyList extends ConsumerStatefulWidget {
  const _PasskeyList({required this.passkeys});

  final List<PasskeyInfo> passkeys;

  @override
  ConsumerState<_PasskeyList> createState() => _PasskeyListState();
}

class _PasskeyListState extends ConsumerState<_PasskeyList> {
  var _busy = false;

  /// A default name that tells passkeys apart: the platform they were made on.
  String get _defaultName => switch (defaultTargetPlatform) {
    _ when kIsWeb => 'Browser passkey',
    TargetPlatform.android => 'Android device',
    TargetPlatform.iOS => 'iPhone or iPad',
    TargetPlatform.macOS => 'Mac',
    TargetPlatform.windows => 'Windows Hello',
    _ => 'Passkey',
  };

  Future<void> _add() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(initial: _defaultName),
    );
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(accountControllerProvider.notifier).addPasskey(name);
      messenger.showSnackBar(
        const SnackBar(content: Text('Passkey added. You can now sign in with it.')),
      );
    } on CancelledException {
      // Prompt dismissed.
    } on AppException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(PasskeyInfo passkey) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this passkey?'),
        content: Text(
          '“${passkey.name}” will no longer sign you in. Also delete it from your device or password manager to tidy up.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(accountControllerProvider.notifier).deletePasskey(passkey.id);
      messenger.showSnackBar(const SnackBar(content: Text('Passkey removed')));
    } on AppException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.passkeys.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('You have no passkey yet.', style: text.bodyMedium),
          )
        else
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border.all(color: palette.line),
              borderRadius: BorderRadius.circular(6),
              color: palette.surface,
            ),
            child: Column(
              children: [
                for (final (i, p) in widget.passkeys.indexed)
                  // One node per passkey, so a screen reader lists them
                  // one by one instead of reading the section as a block.
                  Semantics(
                    container: true,
                    child: Container(
                      decoration: BoxDecoration(
                        border: i == 0 ? null : Border(top: BorderSide(color: palette.line)),
                      ),
                      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                      child: Row(
                        children: [
                          Icon(Icons.key_rounded, size: 20, color: palette.inkMuted),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  [
                                    'Added ${Formatting.shortDate(p.createdAt.toLocal())}',
                                    if (p.lastUsedAt != null)
                                      'last used ${Formatting.shortDate(p.lastUsedAt!.toLocal())}',
                                    p.syncable ? 'synced' : 'this device only',
                                  ].join(' · '),
                                  style: text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove passkey ${p.name}',
                            icon: Icon(Icons.delete_outline_rounded, color: palette.inkMuted),
                            onPressed: () => _delete(p),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _add,
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Add a passkey'),
        ),
      ],
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Name this passkey'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(
          labelText: 'Passkey name',
          helperText: 'For example, the device it lives on.',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Continue')),
      ],
    );
  }
}

class _ThemeChoice extends ConsumerWidget {
  const _ThemeChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return RadioGroup<ThemeMode>(
      groupValue: mode,
      onChanged: (m) {
        if (m != null) ref.read(themeModeProvider.notifier).set(m);
      },
      child: Column(
        children: [
          for (final (value, label) in const [
            (ThemeMode.system, 'Same as the device'),
            (ThemeMode.light, 'Light'),
            (ThemeMode.dark, 'Dark'),
          ])
            RadioListTile<ThemeMode>(
              value: value,
              title: Text(label),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
        ],
      ),
    );
  }
}
