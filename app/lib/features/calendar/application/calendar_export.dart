import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../news/domain/story.dart';
import '../data/calendar_gateway_factory.dart';
import '../data/exported_events_store.dart';
import '../domain/calendar_entry.dart';
import '../domain/calendar_gateway.dart';

/// The platform's calendar gateway. Created on first use, because loading
/// the time zone database is only worth it once the user exports.
final calendarGatewayProvider = FutureProvider<CalendarGateway>((ref) => createCalendarGateway());

final exportedEventsStoreProvider = Provider<ExportedEventsStore?>((ref) {
  final accountId = ref.watch(currentUserProvider.select((u) => u?.id));
  if (accountId == null) return null;
  return ExportedEventsStore(ref.watch(preferencesProvider), accountId: accountId);
});

/// Story ids already in a calendar, to mark them on the favourites page.
class ExportedStoriesController extends Notifier<Map<int, ExportedEvent>> {
  @override
  Map<int, ExportedEvent> build() => ref.watch(exportedEventsStoreProvider)?.read() ?? const {};

  Future<void> record(Map<int, ExportedEvent> added) async {
    final store = ref.read(exportedEventsStoreProvider);
    if (store == null || added.isEmpty) return;
    final next = {...state, ...added};
    state = next;
    await store.write(next);
  }
}

final exportedStoriesProvider =
    NotifierProvider<ExportedStoriesController, Map<int, ExportedEvent>>(
      ExportedStoriesController.new,
    );

/// The export plan shown before saving: one entry per story, with its slot.
class CalendarPlan {
  const CalendarPlan({required this.gateway, required this.entries});

  final CalendarGateway gateway;
  final List<CalendarEntry> entries;

  CalendarDestinationKind get kind => gateway.kind;
  String get zoneName => gateway.zone.name;
}

/// The steps of "export favourites to the calendar", free of any widget:
///
/// 1. [plan]: compute each story's slot with the rule of the brief;
/// 2. [checkPermission] / [requestPermission]: calendar access;
/// 3. [calendars]: where the events can go;
/// 4. [save]: write them, update the ones exported before, and remember
///    the event ids.
class CalendarExportService {
  CalendarExportService(this._ref);

  final Ref _ref;

  Future<CalendarGateway> _gateway() => _ref.read(calendarGatewayProvider.future);

  Future<CalendarPlan> plan(List<Story> stories) async {
    final gateway = await _gateway();
    final builder = CalendarEntryBuilder(zone: gateway.zone);
    final entries = builder.buildAll(stories)..sort((a, b) => a.start.compareTo(b.start));
    return CalendarPlan(gateway: gateway, entries: entries);
  }

  Future<CalendarPermission> checkPermission() async => (await _gateway()).checkPermission();

  Future<CalendarPermission> requestPermission() async => (await _gateway()).requestPermission();

  Future<List<WritableCalendar>> calendars() async => (await _gateway()).writableCalendars();

  /// Writes the plan's entries. Throws an [AppException] when nothing could
  /// be written.
  Future<CalendarSaveResult> save(CalendarPlan plan, {WritableCalendar? calendar}) async {
    if (plan.entries.isEmpty) {
      throw const UnexpectedException('There is nothing to add.');
    }
    final targetId = calendar?.id ?? 'ics';
    final exported = _ref.read(exportedStoriesProvider);
    final known = <int, String>{
      for (final MapEntry(:key, :value) in exported.entries)
        if (value.calendarId == targetId) key: value.eventId,
    };

    final CalendarSaveResult result;
    try {
      result = await plan.gateway.save(plan.entries, calendar: calendar, knownEventIds: known);
    } on AppException {
      rethrow;
    } on Exception {
      throw const UnexpectedException('The events could not be saved to the calendar.');
    }
    if (result.saved == 0) {
      throw const UnexpectedException('The events could not be saved to the calendar.');
    }

    final now = _ref.read(clockProvider).now().toUtc();
    await _ref.read(exportedStoriesProvider.notifier).record({
      for (final MapEntry(:key, :value) in result.eventIds.entries)
        key: ExportedEvent(calendarId: targetId, eventId: value, exportedAt: now),
    });
    return result;
  }
}

final calendarExportServiceProvider = Provider<CalendarExportService>(CalendarExportService.new);
