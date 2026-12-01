import 'dart:convert';

import '../domain/calendar_entry.dart';

/// Writes calendar entries as an iCalendar file (RFC 5545).
///
/// Used on the web, where a browser cannot write into a calendar: the user
/// downloads the file and opens it with Google Calendar, Outlook or Apple
/// Calendar. Every text value is escaped and every line folded as the RFC
/// requires, so a story title can never inject a property of its own.
class IcsWriter {
  const IcsWriter();

  static const productId = '-//Dispatch//Hacker News reader//EN';

  String write(List<CalendarEntry> entries, {required DateTime stamp}) {
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:$productId',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      for (final entry in entries) ..._event(entry, stamp),
      'END:VCALENDAR',
    ];
    return '${lines.map(fold).join('\r\n')}\r\n';
  }

  List<String> _event(CalendarEntry entry, DateTime stamp) => [
    'BEGIN:VEVENT',
    // A stable UID: importing the file again updates the same events
    // instead of duplicating them.
    'UID:hn-story-${entry.story.id}@dispatch',
    'DTSTAMP:${utcStamp(stamp)}',
    'DTSTART:${utcStamp(entry.start)}',
    'DTEND:${utcStamp(entry.end)}',
    'SUMMARY:${escapeText(entry.title)}',
    'DESCRIPTION:${escapeText(entry.description)}',
    'URL:${entry.url}',
    'TRANSP:TRANSPARENT',
    'END:VEVENT',
  ];

  /// `20261204T120000Z`.
  static String utcStamp(DateTime instant) {
    final u = instant.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}'
        'T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  /// Escapes a TEXT value (RFC 5545, 3.3.11).
  static String escapeText(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll(RegExp(r'\r\n|\r|\n'), r'\n')
      // Other control characters have no place in a calendar file.
      .replaceAll(RegExp(r'[\x00-\x08\x0B-\x1F\x7F]'), '');

  /// Folds a content line at 75 octets (RFC 5545, 3.1), without splitting
  /// a multi-byte UTF-8 character.
  static String fold(String line) {
    if (utf8.encode(line).length <= 75) return line;
    final out = StringBuffer();
    var octets = 0;
    var limit = 75;
    for (final rune in line.runes) {
      final char = String.fromCharCode(rune);
      final size = utf8.encode(char).length;
      if (octets + size > limit) {
        out.write('\r\n ');
        octets = 0;
        limit = 74; // the leading space of a continuation counts
      }
      out.write(char);
      octets += size;
    }
    return out.toString();
  }
}
