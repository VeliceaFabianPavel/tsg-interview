import 'dart:convert';

import 'package:dispatch/features/calendar/data/ics_writer.dart';
import 'package:dispatch/features/calendar/domain/calendar_entry.dart';
import 'package:dispatch/features/calendar/domain/local_zone.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

/// UTC as the "local" zone keeps the expected times readable.
class _Utc implements LocalZone {
  @override
  String get name => 'UTC';
  @override
  DateTime wallClock(DateTime instant) => instant.toUtc();
  @override
  DateTime instantAt(int year, int month, int day, int hour) =>
      DateTime.utc(year, month, day, hour);
}

void main() {
  const writer = IcsWriter();
  final builder = CalendarEntryBuilder(zone: _Utc());
  final stamp = DateTime.utc(2026, 12, 4, 10);

  test('writes one event per story with a stable UID and UTC times', () {
    final ics = writer.write([
      builder.build(
        story(id: 9, title: 'Thursday story', publishedAt: DateTime.utc(2026, 12, 3, 9)),
      ),
    ], stamp: stamp);
    expect(ics, startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
    expect(ics, contains('UID:hn-story-9@dispatch\r\n'));
    expect(ics, contains('DTSTAMP:20261204T100000Z\r\n'));
    expect(ics, contains('DTSTART:20261203T120000Z\r\n'));
    expect(ics, contains('DTEND:20261203T180000Z\r\n'));
    expect(ics, contains('URL:https://example.com/a\r\n'));
    // Every line ends with CRLF, none with a bare LF.
    expect(ics.replaceAll('\r\n', ''), isNot(contains('\n')));
  });

  test('escapes text so a title cannot add properties of its own', () {
    final ics = writer.write([
      builder.build(story(title: 'Evil\r\nATTENDEE:mailto:x@example.com; a, b \\ c')),
    ], stamp: stamp);
    expect(ics, contains(r'SUMMARY:Evil\nATTENDEE:mailto:x@example.com\; a\, b \\ c'));
    expect(ics, isNot(contains('\r\nATTENDEE')));
  });

  test('drops control characters', () {
    expect(IcsWriter.escapeText('a\u0000b\u0007c\u007f'), 'abc');
  });

  test('folds long lines at 75 octets without splitting a character', () {
    final line = 'SUMMARY:${'ă' * 60}';
    final folded = IcsWriter.fold(line);
    final parts = folded.split('\r\n ');
    expect(parts.length, greaterThan(1));
    expect(utf8.encode(parts.first).length, lessThanOrEqualTo(75));
    for (final part in parts.skip(1)) {
      expect(utf8.encode(' $part').length, lessThanOrEqualTo(75));
    }
    expect(parts.join(), line, reason: 'unfolding gives the line back');
  });

  test('leaves short lines alone', () {
    expect(IcsWriter.fold('SUMMARY:short'), 'SUMMARY:short');
  });
}
