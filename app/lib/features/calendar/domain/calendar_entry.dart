import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../news/domain/story.dart';
import 'local_zone.dart';
import 'reading_slot.dart';

/// One calendar event, ready to be written to a calendar.
///
/// As the brief requires, the event carries the story's title, author, link
/// and publication date: the title is the event's title, and the event's
/// notes list the author, the publication date, the link and the address of
/// the discussion.
@immutable
class CalendarEntry {
  const CalendarEntry({
    required this.story,
    required this.slot,
    required this.start,
    required this.end,
    required this.title,
    required this.description,
  });

  final Story story;
  final ReadingSlot slot;

  /// Start and end of the event, as UTC instants.
  final DateTime start;
  final DateTime end;

  final String title;
  final String description;

  /// The story's link: the article, or the discussion for text posts.
  Uri get url => story.link;
}

/// Builds [CalendarEntry]s from stories with the [ReadingSlotPolicy].
class CalendarEntryBuilder {
  const CalendarEntryBuilder({required this.zone, this.policy = const ReadingSlotPolicy()});

  final LocalZone zone;
  final ReadingSlotPolicy policy;

  CalendarEntry build(Story story) {
    final published = zone.wallClock(story.publishedAt);
    final slot = policy.slotFor(published);
    final day = slot.day;
    return CalendarEntry(
      story: story,
      slot: slot,
      start: zone.instantAt(day.year, day.month, day.day, slot.window.startHour),
      end: zone.instantAt(day.year, day.month, day.day, slot.window.endHour),
      title: story.title,
      description: describe(story, published),
    );
  }

  List<CalendarEntry> buildAll(Iterable<Story> stories) => [
    for (final story in stories) build(story),
  ];

  /// The notes of the event.
  String describe(Story story, DateTime publishedWallClock) {
    final published = DateFormat('EEEE d MMMM y, HH:mm').format(publishedWallClock);
    return [
      story.title,
      '',
      'Author: ${story.author}',
      'Published: $published (${zone.name})',
      'Link: ${story.link}',
      if (story.url != null) 'Discussion: ${story.discussionUrl}',
      '',
      'Saved from Dispatch, a Hacker News reader.',
    ].join('\n');
  }
}
