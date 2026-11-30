import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_config.dart';
import 'network/http_client_factory.dart';
import 'network/json_http_client.dart';
import 'time/clock.dart';

/// Core services shared by every feature.
///
/// Values that need asynchronous set-up (preferences, configuration) are
/// created once in `main` and handed in with `overrideWithValue`; their
/// default bodies throw so a missing override is caught immediately.

final appConfigProvider = Provider<AppConfig>(
  (ref) => throw UnimplementedError('appConfigProvider must be overridden'),
);

final preferencesProvider = Provider<SharedPreferencesWithCache>(
  (ref) => throw UnimplementedError('preferencesProvider must be overridden'),
);

final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// HTTP for public APIs: no credentials, ever.
final publicHttpProvider = Provider<JsonHttpClient>((ref) {
  final client = createPublicHttpClient();
  ref.onDispose(client.close);
  return JsonHttpClient(client);
});

/// HTTP for the Dispatch account API.
final accountHttpProvider = Provider<JsonHttpClient>((ref) {
  final client = createAccountHttpClient();
  ref.onDispose(client.close);
  return JsonHttpClient(client, maxResponseBytes: 256 * 1024);
});
