import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the refresh token lives between app launches.
abstract interface class RefreshTokenStore {
  /// Whether a previous session may still be alive, so that launching the
  /// app without one does not cost a request.
  Future<bool> mayHaveSession();

  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

/// Android and iOS: the operating system's keystore.
///
/// * Android: the token is encrypted with AES-GCM under a key held by the
///   Android Keystore (hardware-backed where available).
/// * iOS: the Keychain, readable only while the device is unlocked and
///   never migrated to another device through a backup
///   (`unlocked_this_device`).
class SecureRefreshTokenStore implements RefreshTokenStore {
  SecureRefreshTokenStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device),
          );

  static const _key = 'dispatch.refresh_token';
  final FlutterSecureStorage _storage;

  @override
  Future<bool> mayHaveSession() async => await read() != null;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Web: the token itself is never stored by the app. The server keeps it
/// in an HttpOnly, Secure, SameSite=Strict cookie that page scripts cannot
/// read, so a cross-site scripting bug could not steal it.
///
/// The app only remembers *that* it signed in (a boolean, not a secret),
/// to skip the refresh request on a browser that never had a session.
class CookieRefreshTokenStore implements RefreshTokenStore {
  const CookieRefreshTokenStore(this._preferences);

  final SharedPreferencesWithCache _preferences;
  static const hintKey = 'dispatch.v1.web_session';

  @override
  Future<bool> mayHaveSession() async => _preferences.getBool(hintKey) ?? false;

  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String token) => _preferences.setBool(hintKey, true);

  @override
  Future<void> clear() => _preferences.remove(hintKey);
}

/// Tests and previews: an in-memory store.
class MemoryRefreshTokenStore implements RefreshTokenStore {
  String? token;

  @override
  Future<bool> mayHaveSession() async => token != null;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> clear() async => token = null;
}
