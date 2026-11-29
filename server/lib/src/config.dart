import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'webauthn/webauthn_verifier.dart';

/// Server settings, read from the environment (see `server/README` in the
/// manual for every variable). Defaults are for local development; every
/// unsafe combination is refused at start-up rather than at first use.
class ServerConfig {
  ServerConfig({
    required this.host,
    required this.port,
    required this.databasePath,
    required this.relyingParty,
    required this.allowedWebOrigins,
    required this.webRoot,
    required this.trustProxy,
    required this.newsApiOrigin,
    required this.secureCookies,
    this.signInPerMinute = 20,
    this.registrationsPerHour = 20,
    this.androidPackage,
    this.androidCertFingerprints = const [],
    this.appleAppId,
  });

  /// Reads the configuration from [env] (normally `Platform.environment`).
  ///
  /// | Variable | Default | Meaning |
  /// |---|---|---|
  /// | `DISPATCH_HOST` | `127.0.0.1` | Interface to listen on. |
  /// | `DISPATCH_PORT` | `8787` | Port to listen on. |
  /// | `DISPATCH_DB` | `data/dispatch.db` | SQLite database file. |
  /// | `DISPATCH_RP_ID` | `localhost` | WebAuthn RP ID (the site's domain). |
  /// | `DISPATCH_RP_NAME` | `Dispatch` | Name shown in passkey prompts. |
  /// | `DISPATCH_ORIGINS` | `http://localhost:8787` | Web origins allowed for CORS and passkeys, comma-separated. |
  /// | `DISPATCH_WEB_ROOT` | – | Folder of the Flutter web build to serve. |
  /// | `DISPATCH_TRUST_PROXY` | `false` | Read the client IP from `X-Forwarded-For`. |
  /// | `DISPATCH_NEWS_API` | `https://hn.algolia.com` | Origin the web app may fetch news from (CSP). |
  /// | `DISPATCH_ANDROID_PACKAGE` | – | Android package name, for Digital Asset Links. |
  /// | `DISPATCH_ANDROID_CERT_SHA256` | – | Signing-certificate SHA-256 fingerprints, comma-separated. |
  /// | `DISPATCH_APPLE_APP_ID` | – | `TEAMID.bundle.id`, for the iOS associated domain. |
  /// | `DISPATCH_SIGN_IN_PER_MINUTE` | `20` | Sign-in attempts per IP address per minute. |
  /// | `DISPATCH_REGISTRATIONS_PER_HOUR` | `20` | New accounts per IP address per hour. |
  factory ServerConfig.fromEnvironment(Map<String, String> env) {
    String? read(String name) {
      final value = env[name]?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final host = read('DISPATCH_HOST') ?? '127.0.0.1';
    final port = int.tryParse(read('DISPATCH_PORT') ?? '8787');
    if (port == null || port < 1 || port > 65535) {
      throw ConfigException('DISPATCH_PORT must be a port number');
    }
    final rpId = (read('DISPATCH_RP_ID') ?? 'localhost').toLowerCase();
    if (!RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$')
        .hasMatch(rpId)) {
      throw ConfigException('DISPATCH_RP_ID must be a domain name, such as example.com');
    }

    final origins = <String>{};
    for (final raw in (read('DISPATCH_ORIGINS') ?? 'http://localhost:$port').split(',')) {
      final origin = raw.trim();
      if (origin.isEmpty) continue;
      origins.add(_validateOrigin(origin, rpId));
    }
    if (origins.isEmpty) throw ConfigException('DISPATCH_ORIGINS is empty');

    final fingerprints = <String>[];
    for (final raw in (read('DISPATCH_ANDROID_CERT_SHA256') ?? '').split(',')) {
      final value = raw.trim().toUpperCase();
      if (value.isEmpty) continue;
      if (!RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$').hasMatch(value)) {
        throw ConfigException(
          'DISPATCH_ANDROID_CERT_SHA256 must be colon-separated SHA-256 fingerprints',
        );
      }
      fingerprints.add(value);
    }

    final newsApi = Uri.parse(read('DISPATCH_NEWS_API') ?? 'https://hn.algolia.com');
    if (!newsApi.hasScheme || newsApi.host.isEmpty) {
      throw ConfigException('DISPATCH_NEWS_API must be an origin such as https://hn.algolia.com');
    }

    int limit(String name, int fallback) {
      final raw = read(name);
      if (raw == null) return fallback;
      final value = int.tryParse(raw);
      if (value == null || value < 1 || value > 100000) {
        throw ConfigException('$name must be a positive number');
      }
      return value;
    }

    final allOrigins = {
      ...origins,
      // An Android app proves its identity to WebAuthn with the hash of its
      // signing certificate, not with a web origin.
      for (final f in fingerprints) androidOrigin(f),
    };

    return ServerConfig(
      host: host,
      port: port,
      databasePath: read('DISPATCH_DB') ?? 'data/dispatch.db',
      relyingParty: RelyingParty(
        id: rpId,
        name: read('DISPATCH_RP_NAME') ?? 'Dispatch',
        origins: allOrigins,
      ),
      allowedWebOrigins: origins,
      webRoot: read('DISPATCH_WEB_ROOT'),
      trustProxy: read('DISPATCH_TRUST_PROXY') == 'true',
      newsApiOrigin: newsApi.origin,
      // Browsers accept Secure cookies from http://localhost, so the
      // cookie is always Secure; only plain-HTTP non-local origins would
      // need otherwise, and those are refused above.
      secureCookies: true,
      signInPerMinute: limit('DISPATCH_SIGN_IN_PER_MINUTE', 20),
      registrationsPerHour: limit('DISPATCH_REGISTRATIONS_PER_HOUR', 20),
      androidPackage: read('DISPATCH_ANDROID_PACKAGE'),
      androidCertFingerprints: fingerprints,
      appleAppId: read('DISPATCH_APPLE_APP_ID'),
    );
  }

  final String host;
  final int port;
  final String databasePath;
  final RelyingParty relyingParty;

  /// Web origins allowed to call the API from a browser (CORS).
  final Set<String> allowedWebOrigins;
  final String? webRoot;
  final bool trustProxy;
  final String newsApiOrigin;
  final bool secureCookies;
  final int signInPerMinute;
  final int registrationsPerHour;
  final String? androidPackage;
  final List<String> androidCertFingerprints;
  final String? appleAppId;

  /// The WebAuthn origin of an Android app signed with the certificate
  /// [fingerprint] (`AB:CD:...`): `android:apk-key-hash:` and the
  /// base64url SHA-256 of the certificate.
  static String androidOrigin(String fingerprint) {
    final bytes = [for (final part in fingerprint.split(':')) int.parse(part, radix: 16)];
    return 'android:apk-key-hash:${base64Url.encode(bytes).replaceAll('=', '')}';
  }

  static String _validateOrigin(String origin, String rpId) {
    final uri = Uri.tryParse(origin);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty || uri.origin != origin) {
      throw ConfigException('"$origin" is not an origin (scheme://host[:port], no path)');
    }
    final local = uri.host == 'localhost' || uri.host == '127.0.0.1';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) {
      throw ConfigException('"$origin" must use HTTPS (plain HTTP is allowed for localhost only)');
    }
    // WebAuthn: the RP ID must be the origin's host or a parent domain of it.
    if (uri.host != rpId && !uri.host.endsWith('.$rpId')) {
      throw ConfigException('"$origin" is not on the RP ID domain $rpId');
    }
    return origin;
  }

  /// Fingerprint of the configuration, for the start-up log (no secrets in
  /// it, but no reason to print every value either).
  String get summary {
    final digest = sha256.convert(
      utf8.encode([relyingParty.id, ...relyingParty.origins].join('|')),
    );
    return 'rp=${relyingParty.id} origins=${allowedWebOrigins.join(',')} '
        'android=${androidCertFingerprints.length} web=${webRoot ?? '-'} config=${digest.toString().substring(0, 8)}';
  }

  /// Checks that [webRoot] exists, when set.
  void validateFileSystem() {
    final root = webRoot;
    if (root != null && !File('$root/index.html').existsSync()) {
      throw ConfigException('DISPATCH_WEB_ROOT has no index.html: $root');
    }
  }
}

class ConfigException implements Exception {
  ConfigException(this.message);
  final String message;

  @override
  String toString() => 'Configuration error: $message';
}
