import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/dispatch_app.dart';
import 'core/config/app_config.dart';
import 'core/providers.dart';

/// Starts Dispatch.
///
/// The few things that must exist before the first frame are created here
/// and handed to Riverpod: the validated configuration and the
/// `shared_preferences` cache. Everything else is created lazily by the
/// providers that need it.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // On the web, build the accessibility tree from the start. Screen readers
  // need it, and so do the Playwright end-to-end tests, which find buttons
  // and fields by their accessible names.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();

  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['IBM Plex'], text);
  });

  final preferences = await SharedPreferencesWithCache.create(
    cacheOptions: const SharedPreferencesWithCacheOptions(),
  );
  final config = AppConfig.fromEnvironment(webOrigin: kIsWeb ? Uri.base : null);

  runApp(
    ProviderScope(
      // Failed requests are retried by the user (pull to refresh, "Try
      // again"), not silently in the background.
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(config),
        preferencesProvider.overrideWithValue(preferences),
      ],
      child: const DispatchApp(),
    ),
  );
}
