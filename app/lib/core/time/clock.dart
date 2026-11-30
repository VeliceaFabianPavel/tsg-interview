/// The source of "now" for the whole app.
///
/// Code never calls `DateTime.now()` directly: it asks a [Clock]. Tests
/// pass a fixed clock, which makes relative times ("3 h ago") and calendar
/// slots reproducible.
abstract interface class Clock {
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

class FixedClock implements Clock {
  const FixedClock(this.instant);

  final DateTime instant;

  @override
  DateTime now() => instant;
}
