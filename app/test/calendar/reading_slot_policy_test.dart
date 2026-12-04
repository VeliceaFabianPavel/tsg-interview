import 'package:dispatch/features/calendar/data/device_calendar_gateway.dart';
import 'package:dispatch/features/calendar/domain/calendar_entry.dart';
import 'package:dispatch/features/calendar/domain/reading_slot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../support/fixtures.dart';

void main() {
  const policy = ReadingSlotPolicy();

  group('ReadingSlotPolicy, the rule of the brief', () {
    test('classifies every day of the week', () {
      expect(
        {for (var d = DateTime.monday; d <= DateTime.sunday; d++) d: policy.kindOf(d)},
        {
          DateTime.monday: DayKind.odd,
          DateTime.tuesday: DayKind.even,
          DateTime.wednesday: DayKind.odd,
          DateTime.thursday: DayKind.even,
          DateTime.friday: DayKind.odd,
          DateTime.saturday: DayKind.weekend,
          DateTime.sunday: DayKind.weekend,
        },
      );
    });

    test('gives each kind of day its window', () {
      expect(policy.windowOf(DayKind.even), const TimeWindow(12, 18));
      expect(policy.windowOf(DayKind.odd), const TimeWindow(14, 20));
      expect(policy.windowOf(DayKind.weekend), const TimeWindow(8, 12));
    });

    test('keeps the slot on the day of the moment, at any hour of it', () {
      // Every hour of a whole week, 30 November to 6 December 2026.
      for (var h = 0; h < 7 * 24; h++) {
        final moment = DateTime(2026, 11, 30).add(Duration(hours: h, minutes: 59));
        final slot = policy.slotFor(moment);
        expect(slot.day, DateTime(moment.year, moment.month, moment.day), reason: '$moment');
        expect(slot.window, policy.windowOf(policy.kindOf(moment.weekday)), reason: '$moment');
      }
    });

    test('refuses a weekday that does not exist', () {
      expect(() => policy.kindOf(0), throwsArgumentError);
      expect(() => policy.kindOf(8), throwsArgumentError);
    });
  });

  group('CalendarEntryBuilder in Europe/Bucharest', () {
    late CalendarEntryBuilder builder;

    setUpAll(() {
      tzdata.initializeTimeZones();
      builder = CalendarEntryBuilder(zone: TzLocalZone(tz.getLocation('Europe/Bucharest')));
    });

    test('places a Tuesday story from 12:00 to 18:00 local time', () {
      final entry = builder.build(story(publishedAt: DateTime.utc(2026, 12, 1, 7)));
      expect(entry.start, DateTime.utc(2026, 12, 1, 10));
      expect(entry.end, DateTime.utc(2026, 12, 1, 16));
    });

    test('uses the local day, not the UTC day', () {
      // Monday 23:30 UTC is already Tuesday 01:30 in Bucharest.
      final entry = builder.build(story(publishedAt: DateTime.utc(2026, 11, 30, 23, 30)));
      expect(entry.slot.kind, DayKind.even);
      expect(entry.start, DateTime.utc(2026, 12, 1, 10));
    });

    test('follows daylight saving time on the day the clocks change', () {
      // Sunday 29 March 2026: clocks go forward at 03:00, so 08:00 is UTC+3.
      final spring = builder.build(story(publishedAt: DateTime.utc(2026, 3, 29, 9)));
      expect(spring.start, DateTime.utc(2026, 3, 29, 5));
      expect(spring.end, DateTime.utc(2026, 3, 29, 9));
      // Sunday 25 October 2026: clocks go back at 04:00, so 08:00 is UTC+2.
      final autumn = builder.build(story(publishedAt: DateTime.utc(2026, 10, 25, 9)));
      expect(autumn.start, DateTime.utc(2026, 10, 25, 6));
      expect(autumn.end, DateTime.utc(2026, 10, 25, 10));
    });

    test('describes the story with its title, author, date and link', () {
      final entry = builder.build(
        story(
          id: 42,
          title: 'Night trains',
          author: 'railfan',
          url: 'https://example.com/trains',
          publishedAt: DateTime.utc(2026, 11, 30, 16, 45),
        ),
      );
      expect(entry.title, 'Night trains');
      expect(entry.description, contains('Author: railfan'));
      expect(
        entry.description,
        contains('Published: Monday 30 November 2026, 18:45 (Europe/Bucharest)'),
      );
      expect(entry.description, contains('Link: https://example.com/trains'));
      expect(entry.description, contains('Discussion: https://news.ycombinator.com/item?id=42'));
    });

    test('links an Ask HN post to its discussion', () {
      final entry = builder.build(story(id: 7, url: null));
      expect(entry.description, contains('Link: https://news.ycombinator.com/item?id=7'));
      expect(entry.description, isNot(contains('Discussion:')));
    });
  });
}
