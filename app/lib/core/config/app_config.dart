import 'package:flutter/foundation.dart';

/// Build-time configuration of the app.
///
/// Values come from `--dart-define` so that no endpoint or secret is
/// hard-coded in the sources:
///
/// ```sh
/// flutter run --dart-define=DISPATCH_API_URL=https://dispatch.example.com/api/v1/
/// ```
@immutable
class AppConfig {
  const AppConfig({required this.newsApiBaseUrl, required this.accountApiBaseUrl});

  /// Reads the configuration from the environment and validates it.
  ///
  /// [webOrigin] is the origin the web build is served from. When the web
  /// build is served by the Dispatch server (the recommended setup), the
  /// account API lives on the same origin, so no value has to be passed.
  factory AppConfig.fromEnvironment({Uri? webOrigin}) {
    const newsUrl = String.fromEnvironment(
      'HN_API_URL',
      defaultValue: 'https://hn.algolia.com/api/v1/',
    );
    const accountUrl = String.fromEnvironment('DISPATCH_API_URL');

    final Uri account;
    if (accountUrl.isNotEmpty) {
      account = Uri.parse(accountUrl);
    } else if (webOrigin != null) {
      account = webOrigin.replace(path: '/api/v1/', query: null, fragment: null);
    } else {
      // Android emulators reach the host machine at 10.0.2.2.
      account = Uri.parse('http://10.0.2.2:8787/api/v1/');
    }

    return AppConfig(
      newsApiBaseUrl: requireSecureEndpoint(Uri.parse(newsUrl)),
      accountApiBaseUrl: requireSecureEndpoint(account),
    );
  }

  /// Base URL of the Hacker News search API (Algolia).
  final Uri newsApiBaseUrl;

  /// Base URL of the Dispatch account server (`/api/v1/`).
  final Uri accountApiBaseUrl;

  /// Hosts on which plain HTTP is tolerated: they never leave the machine
  /// (or the emulator's virtual network).
  static const _loopbackHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};

  /// Rejects any endpoint that is not HTTPS, except loopback addresses used
  /// during development. Tokens and passwords must never travel in clear.
  static Uri requireSecureEndpoint(Uri uri) {
    final isHttps = uri.scheme == 'https';
    final isLocalHttp = uri.scheme == 'http' && _loopbackHosts.contains(uri.host);
    if (!isHttps && !isLocalHttp) {
      throw ArgumentError.value(
        uri.toString(),
        'endpoint',
        'must use https (http is only allowed for localhost)',
      );
    }
    if (uri.userInfo.isNotEmpty) {
      throw ArgumentError.value(uri.toString(), 'endpoint', 'must not contain credentials');
    }
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return uri.replace(path: path);
  }
}
