import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;

import '../domain/calendar_entry.dart';
import '../domain/calendar_gateway.dart';
import '../domain/local_zone.dart';

/// [CalendarGateway] for Android and iOS, built on `device_calendar`
/// (as the brief requires).
///
/// * Permissions: `hasPermissions` / `requestPermissions` of the plugin,
///   which show the system prompt (READ/WRITE_CALENDAR on Android, full
///   calendar access on iOS 17+).
/// * Time zones: events need a `TZDateTime`, so the device's IANA zone is
///   read with `flutter_timezone` and resolved with `package:timezone`.
/// * Duplicates: when a story was exported before into the same calendar,
///   its event is updated in place. If the user deleted that event in the
///   meantime, a new one is created.
class DeviceCalendarGateway implements CalendarGateway {
  DeviceCalendarGateway._(this._plugin, this._location);

  /// Loads the time zone database and the device's zone.
  static Future<DeviceCalendarGateway> create() async {
    tz_data.initializeTimeZones();
    Location location;
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      location = getLocation(info.identifier);
    } on Exception {
      // Unknown identifier or plugin failure: fall back to UTC rather than
      // refusing to export.
      location = UTC;
    }
    return DeviceCalendarGateway._(DeviceCalendarPlugin(), location);
  }

  final DeviceCalendarPlugin _plugin;
  final Location _location;

  @override
  CalendarDestinationKind get kind => CalendarDestinationKind.deviceCalendar;

  @override
  LocalZone get zone => TzLocalZone(_location);

  @override
  Future<CalendarPermission> checkPermission() async {
    final result = await _plugin.hasPermissions();
    return result.data == true ? CalendarPermission.granted : CalendarPermission.denied;
  }

  @override
  Future<CalendarPermission> requestPermission() async {
    try {
      final result = await _plugin.requestPermissions();
      return result.data == true ? CalendarPermission.granted : CalendarPermission.denied;
    } on PlatformException {
      return CalendarPermission.denied;
    }
  }

  @override
  Future<List<WritableCalendar>> writableCalendars() async {
    final result = await _plugin.retrieveCalendars();
    final calendars = result.data ?? const <Calendar>[];
    final writable = [
      for (final c in calendars)
        if (c.id != null && c.isReadOnly != true)
          WritableCalendar(
            id: c.id!,
            name: (c.name?.trim().isNotEmpty ?? false) ? c.name!.trim() : 'Calendar',
            accountName: c.accountName,
            isDefault: c.isDefault ?? false,
            color: c.color,
          ),
    ];
    writable.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return writable;
  }

  @override
  Future<CalendarSaveResult> save(
    List<CalendarEntry> entries, {
    WritableCalendar? calendar,
    Map<int, String> knownEventIds = const {},
  }) async {
    if (calendar == null) {
      throw ArgumentError.notNull('calendar');
    }
    var created = 0;
    var updated = 0;
    final failed = <int>[];
    final eventIds = <int, String>{};

    for (final entry in entries) {
      final previousId = knownEventIds[entry.story.id];
      var eventId = await _write(entry, calendar.id, previousId);
      if (eventId != null && previousId != null) {
        updated++;
      } else if (eventId == null && previousId != null) {
        // The earlier event is gone (deleted by the user): create a new one.
        eventId = await _write(entry, calendar.id, null);
        if (eventId != null) created++;
      } else if (eventId != null) {
        created++;
      }
      if (eventId == null) {
        failed.add(entry.story.id);
      } else {
        eventIds[entry.story.id] = eventId;
      }
    }
    return CalendarSaveResult(
      destination: calendar.name,
      created: created,
      updated: updated,
      failedStoryIds: failed,
      eventIds: eventIds,
    );
  }

  Future<String?> _write(CalendarEntry entry, String calendarId, String? eventId) async {
    final event = Event(
      calendarId,
      eventId: eventId,
      title: entry.title,
      description: entry.description,
      start: TZDateTime.from(entry.start, _location),
      end: TZDateTime.from(entry.end, _location),
      url: entry.url,
      availability: Availability.Free,
    );
    try {
      final result = await _plugin.createOrUpdateEvent(event);
      if (result == null || !result.isSuccess) return null;
      return result.data;
    } on PlatformException {
      return null;
    }
  }
}

/// [LocalZone] backed by the IANA database of `package:timezone`.
class TzLocalZone implements LocalZone {
  const TzLocalZone(this.location);

  final Location location;

  @override
  String get name => location.name;

  @override
  DateTime wallClock(DateTime instant) => TZDateTime.from(instant, location);

  @override
  DateTime instantAt(int year, int month, int day, int hour) =>
      TZDateTime(location, year, month, day, hour).toUtc();
}
