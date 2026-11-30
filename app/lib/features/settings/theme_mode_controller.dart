import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

/// Light, dark or the system's choice; remembered on the device.
class ThemeModeController extends Notifier<ThemeMode> {
  static const key = 'dispatch.v1.theme_mode';

  @override
  ThemeMode build() {
    final stored = ref.watch(preferencesProvider).getString(key);
    return ThemeMode.values.firstWhere((m) => m.name == stored, orElse: () => ThemeMode.system);
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(preferencesProvider).setString(key, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
