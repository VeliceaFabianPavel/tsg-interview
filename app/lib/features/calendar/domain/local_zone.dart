/// The time zone in which calendar slots are computed.
///
/// A slot is defined in wall-clock time ("Tuesday 12:00"), while events are
/// stored as instants. This interface converts between the two. On Android
/// and iOS it is backed by the IANA database of `package:timezone` and the
/// device's zone; on the web by the browser's own local time.
abstract interface class LocalZone {
  /// A readable name, e.g. `Europe/Bucharest`.
  String get name;

  /// The wall-clock time of [instant] in this zone. Only the year, month,
  /// day, hour, minute and weekday of the result are meaningful.
  DateTime wallClock(DateTime instant);

  /// The instant (UTC) at which the wall clock of this zone shows the given
  /// date and hour.
  DateTime instantAt(int year, int month, int day, int hour);
}

/// The zone of the running platform, through `DateTime.toLocal()`.
class SystemLocalZone implements LocalZone {
  const SystemLocalZone();

  @override
  String get name => DateTime.now().timeZoneName;

  @override
  DateTime wallClock(DateTime instant) => instant.toLocal();

  @override
  DateTime instantAt(int year, int month, int day, int hour) =>
      DateTime(year, month, day, hour).toUtc();
}
