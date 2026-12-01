import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../core/time/clock.dart';
import '../domain/calendar_entry.dart';
import '../domain/calendar_gateway.dart';
import '../domain/local_zone.dart';
import 'ics_writer.dart';

/// [CalendarGateway] for the web build.
///
/// Browsers give web pages no access to the user's calendar, and
/// `device_calendar` has no web implementation. The web build therefore
/// writes the same events into an iCalendar file and downloads it; opening
/// the file adds the events to Google Calendar, Outlook or Apple Calendar.
/// The file is produced in memory: nothing is uploaded anywhere.
class IcsDownloadGateway implements CalendarGateway {
  const IcsDownloadGateway({this.clock = const SystemClock(), this.writer = const IcsWriter()});

  final Clock clock;
  final IcsWriter writer;

  @override
  CalendarDestinationKind get kind => CalendarDestinationKind.icsFile;

  @override
  LocalZone get zone => const SystemLocalZone();

  @override
  Future<CalendarPermission> checkPermission() async => CalendarPermission.notNeeded;

  @override
  Future<CalendarPermission> requestPermission() async => CalendarPermission.notNeeded;

  @override
  Future<List<WritableCalendar>> writableCalendars() async => const [];

  @override
  Future<CalendarSaveResult> save(
    List<CalendarEntry> entries, {
    WritableCalendar? calendar,
    Map<int, String> knownEventIds = const {},
  }) async {
    final now = clock.now();
    final content = writer.write(entries, stamp: now);
    final fileName = 'dispatch-favourites-${_date(now)}.ics';

    final blob = web.Blob(
      [content.toJS].toJS,
      web.BlobPropertyBag(type: 'text/calendar;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    try {
      final anchor = web.HTMLAnchorElement()
        ..href = url
        ..download = fileName
        ..rel = 'noopener';
      web.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
    } finally {
      // Give the browser a moment to start the download before revoking.
      Future<void>.delayed(const Duration(seconds: 2), () => web.URL.revokeObjectURL(url));
    }

    return CalendarSaveResult(
      destination: fileName,
      created: entries.length,
      updated: 0,
      failedStoryIds: const [],
      eventIds: {for (final e in entries) e.story.id: 'hn-story-${e.story.id}@dispatch'},
    );
  }

  static String _date(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
}
