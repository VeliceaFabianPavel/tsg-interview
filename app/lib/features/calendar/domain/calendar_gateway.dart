import 'package:flutter/foundation.dart';

import 'calendar_entry.dart';
import 'local_zone.dart';

/// Whether the app may write to the calendar.
enum CalendarPermission {
  granted,
  denied,

  /// The platform needs no permission (the web downloads a file).
  notNeeded,
}

/// How events reach the user's calendar.
enum CalendarDestinationKind {
  /// Written straight into a calendar on the device (Android, iOS).
  deviceCalendar,

  /// Saved as an iCalendar (.ics) file the user opens with their calendar
  /// application (web, where browsers cannot reach a calendar).
  icsFile,
}

/// A calendar on the device the app is allowed to write to.
@immutable
class WritableCalendar {
  const WritableCalendar({
    required this.id,
    required this.name,
    this.accountName,
    this.isDefault = false,
    this.color,
  });

  final String id;
  final String name;
  final String? accountName;
  final bool isDefault;

  /// ARGB colour of the calendar, when the platform reports one.
  final int? color;

  @override
  bool operator ==(Object other) => other is WritableCalendar && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// What happened when entries were saved.
@immutable
class CalendarSaveResult {
  const CalendarSaveResult({
    required this.destination,
    required this.created,
    required this.updated,
    required this.failedStoryIds,
    required this.eventIds,
  });

  /// The calendar's name, or the name of the downloaded file.
  final String destination;

  /// Events written for the first time.
  final int created;

  /// Events that already existed (exported earlier) and were updated in
  /// place instead of being duplicated.
  final int updated;

  /// Stories whose event could not be written.
  final List<int> failedStoryIds;

  /// The platform's event id for each story written, used to update the
  /// same event on a later export.
  final Map<int, String> eventIds;

  int get saved => created + updated;
}

/// Writes calendar entries to the platform's calendar.
///
/// Two implementations exist: `device_calendar` on Android and iOS, and an
/// `.ics` download on the web. The export flow and its tests only see this
/// interface.
abstract interface class CalendarGateway {
  CalendarDestinationKind get kind;

  /// The zone slots are computed in.
  LocalZone get zone;

  Future<CalendarPermission> checkPermission();

  /// Asks the operating system for access; shows its permission prompt.
  Future<CalendarPermission> requestPermission();

  /// Calendars the app may write to. Empty for [CalendarDestinationKind.icsFile].
  Future<List<WritableCalendar>> writableCalendars();

  /// Writes [entries]. [knownEventIds] maps story ids to events created by an
  /// earlier export into the same [calendar]; those events are updated.
  Future<CalendarSaveResult> save(
    List<CalendarEntry> entries, {
    WritableCalendar? calendar,
    Map<int, String> knownEventIds = const {},
  });
}
