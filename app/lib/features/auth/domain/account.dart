import 'package:flutter/foundation.dart';

import '../../../core/network/app_exception.dart';

/// The signed-in person.
@immutable
class User {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.createdAt,
  });

  /// Opaque, random account id from the server. Also used to keep each
  /// account's favourites apart on a shared device.
  final String id;
  final String email;
  final String displayName;
  final DateTime createdAt;

  static User fromJson(Object? json) {
    if (json is! Map<String, dynamic>) throw const BadResponseException();
    final id = json['id'];
    final email = json['email'];
    final name = json['displayName'];
    final created = json['createdAt'];
    if (id is! String || !RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id)) {
      // The id ends up in preference keys: only accept a safe alphabet.
      throw const BadResponseException();
    }
    if (email is! String || name is! String || created is! String) {
      throw const BadResponseException();
    }
    return User(
      id: id,
      email: email,
      displayName: name,
      createdAt: DateTime.tryParse(created)?.toUtc() ?? DateTime.utc(1970),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is User && other.id == id && other.email == email && other.displayName == displayName;

  @override
  int get hashCode => Object.hash(id, email, displayName);
}

/// A passkey registered on the account.
@immutable
class PasskeyInfo {
  const PasskeyInfo({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.syncable,
    this.lastUsedAt,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime? lastUsedAt;

  /// Whether the passkey is synced across devices by its provider
  /// (iCloud Keychain, Google Password Manager ...), as reported by the
  /// authenticator's "backup eligible" flag.
  final bool syncable;

  static PasskeyInfo fromJson(Object? json) {
    if (json is! Map<String, dynamic>) throw const BadResponseException();
    final id = json['id'];
    final name = json['name'];
    final created = json['createdAt'];
    if (id is! String || name is! String || created is! String) {
      throw const BadResponseException();
    }
    final lastUsed = json['lastUsedAt'];
    return PasskeyInfo(
      id: id,
      name: name,
      createdAt: DateTime.tryParse(created)?.toUtc() ?? DateTime.utc(1970),
      lastUsedAt: lastUsed is String ? DateTime.tryParse(lastUsed)?.toUtc() : null,
      syncable: json['syncable'] == true,
    );
  }
}

/// The account page's data: the person and their passkeys.
@immutable
class Account {
  const Account({required this.user, required this.passkeys});

  final User user;
  final List<PasskeyInfo> passkeys;

  static Account fromJson(Object? json) {
    if (json is! Map<String, dynamic>) throw const BadResponseException();
    final passkeys = json['passkeys'];
    return Account(
      user: User.fromJson(json['user']),
      passkeys: passkeys is List ? List.unmodifiable(passkeys.map(PasskeyInfo.fromJson)) : const [],
    );
  }
}

/// Whether someone is signed in.
@immutable
sealed class AuthState {
  const AuthState();
}

final class SignedOut extends AuthState {
  const SignedOut({this.notice});

  /// Why the session ended, when it was not the user's choice
  /// (expired, revoked from another device).
  final String? notice;
}

final class SignedIn extends AuthState {
  const SignedIn(this.user);
  final User user;
}
