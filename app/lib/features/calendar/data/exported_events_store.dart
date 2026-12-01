import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where a story's event was written: needed to update it instead of
/// creating a duplicate on the next export.
@immutable
class ExportedEvent {
  const ExportedEvent({required this.calendarId, required this.eventId, required this.exportedAt});

  /// The device calendar id, or `ics` for a downloaded file.
  final String calendarId;
  final String eventId;
  final DateTime exportedAt;
}

/// Remembers, per account, which favourites were exported and where.
class ExportedEventsStore {
  ExportedEventsStore(this._prefs, {required String accountId})
    : key = 'dispatch.v1.$accountId.calendar';

  static const schemaVersion = 1;
  final SharedPreferencesWithCache _prefs;
  final String key;

  Map<int, ExportedEvent> read() {
    final raw = _prefs.getString(key);
    if (raw == null) return const {};
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic> || json['v'] != schemaVersion) return const {};
      final events = json['events'];
      if (events is! Map<String, dynamic>) return const {};
      final result = <int, ExportedEvent>{};
      events.forEach((storyId, value) {
        final id = int.tryParse(storyId);
        if (id == null || value is! Map<String, dynamic>) return;
        final calendarId = value['calendarId'];
        final eventId = value['eventId'];
        final at = value['exportedAt'] is String
            ? DateTime.tryParse(value['exportedAt'] as String)
            : null;
        if (calendarId is String && eventId is String && at != null) {
          result[id] = ExportedEvent(calendarId: calendarId, eventId: eventId, exportedAt: at);
        }
      });
      return result;
    } on FormatException {
      return const {};
    }
  }

  Future<void> write(Map<int, ExportedEvent> events) => _prefs.setString(
    key,
    jsonEncode({
      'v': schemaVersion,
      'events': {
        for (final MapEntry(:key, :value) in events.entries)
          '$key': {
            'calendarId': value.calendarId,
            'eventId': value.eventId,
            'exportedAt': value.exportedAt.toUtc().toIso8601String(),
          },
      },
    }),
  );
}
