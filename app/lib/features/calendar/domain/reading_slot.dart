import 'package:flutter/foundation.dart';

/// The kind of day a story falls on, as the brief defines it.
enum DayKind {
  /// Tuesday and Thursday (ISO weekdays 2 and 4).
  even('Tuesday and Thursday'),

  /// Monday, Wednesday and Friday (ISO weekdays 1, 3 and 5).
  odd('Monday, Wednesday and Friday'),

  /// Saturday and Sunday.
  weekend('Saturday and Sunday');

  const DayKind(this.days);

  /// The days of this kind, for explanations in the interface.
  final String days;
}

/// A span of whole hours within one day, e.g. 12:00–18:00.
@immutable
class TimeWindow {
  const TimeWindow(this.startHour, this.endHour)
    : assert(startHour >= 0 && startHour < endHour && endHour <= 24);

  final int startHour;
  final int endHour;

  @override
  bool operator ==(Object other) =>
      other is TimeWindow && other.startHour == startHour && other.endHour == endHour;

  @override
  int get hashCode => Object.hash(startHour, endHour);

  @override
  String toString() => 'TimeWindow($startHour–$endHour)';
}

/// The calendar slot of one story: a day and a time window on it.
@immutable
class ReadingSlot {
  const ReadingSlot({required this.day, required this.kind, required this.window});

  /// The day, as a local calendar date (the time fields are zero).
  final DateTime day;
  final DayKind kind;
  final TimeWindow window;

  @override
  bool operator ==(Object other) =>
      other is ReadingSlot && other.day == day && other.kind == kind && other.window == window;

  @override
  int get hashCode => Object.hash(day, kind, window);

  @override
  String toString() => 'ReadingSlot(${day.toIso8601String()}, $kind, $window)';
}

/// The rule of the brief that decides when a favourite goes in the calendar:
///
/// | Day                          | Window        |
/// |------------------------------|---------------|
/// | Tuesday, Thursday ("even")   | 12:00 – 18:00 |
/// | Monday, Wednesday, Friday ("odd") | 14:00 – 20:00 |
/// | Saturday, Sunday (weekend)   | 08:00 – 12:00 |
///
/// The day is the story's publication day in the device's time zone, so
/// the event lands on the same date the reader sees next to the story.
/// The class has no state and no dependencies: it is the single place the
/// rule is written, and it is tested exhaustively.
class ReadingSlotPolicy {
  const ReadingSlotPolicy();

  static const evenDayWindow = TimeWindow(12, 18);
  static const oddDayWindow = TimeWindow(14, 20);
  static const weekendWindow = TimeWindow(8, 12);

  /// Classifies an ISO weekday ([DateTime.monday] = 1 … [DateTime.sunday] = 7).
  DayKind kindOf(int weekday) {
    if (weekday < DateTime.monday || weekday > DateTime.sunday) {
      throw ArgumentError.value(weekday, 'weekday', 'must be 1 (Monday) to 7 (Sunday)');
    }
    if (weekday == DateTime.saturday || weekday == DateTime.sunday) {
      return DayKind.weekend;
    }
    return weekday.isEven ? DayKind.even : DayKind.odd;
  }

  TimeWindow windowOf(DayKind kind) => switch (kind) {
    DayKind.even => evenDayWindow,
    DayKind.odd => oddDayWindow,
    DayKind.weekend => weekendWindow,
  };

  /// The slot for a moment given as local wall-clock time.
  ReadingSlot slotFor(DateTime localWallClock) {
    final kind = kindOf(localWallClock.weekday);
    return ReadingSlot(
      day: DateTime(localWallClock.year, localWallClock.month, localWallClock.day),
      kind: kind,
      window: windowOf(kind),
    );
  }
}
