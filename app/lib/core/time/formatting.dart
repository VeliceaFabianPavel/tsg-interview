import 'package:intl/intl.dart';

/// Date and number formatting used across the interface.
///
/// All formatting lives here so every screen speaks the same way:
/// "3 h ago", "Thu 4 Dec, 14:37", "1.2k".
abstract final class Formatting {
  /// "just now", "12 min ago", "3 h ago", "2 days ago", then a date.
  static String relative(DateTime instant, DateTime now) {
    final diff = now.difference(instant);
    if (diff.isNegative || diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    if (diff.inDays == 1) return 'yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return shortDate(instant.toLocal());
  }

  /// The publication date of a story in a list: "Thu 4 Dec, 14:37", with
  /// the year when it is not the current one.
  static String storyDate(DateTime instant, DateTime now) {
    final local = instant.toLocal();
    final pattern = local.year == now.toLocal().year ? 'EEE d MMM, HH:mm' : 'd MMM y, HH:mm';
    return DateFormat(pattern).format(local);
  }

  /// "Thu 4 Dec 2026, 14:37" in local time.
  static String dateTime(DateTime instant) =>
      DateFormat('EEE d MMM y, HH:mm').format(instant.toLocal());

  /// "4 Dec 2026".
  static String shortDate(DateTime instant) => DateFormat('d MMM y').format(instant);

  /// "Thursday 4 December".
  static String longDay(DateTime day) => DateFormat('EEEE d MMMM').format(day);

  /// "Thu 4 Dec".
  static String shortDay(DateTime day) => DateFormat('EEE d MMM').format(day);

  /// "12:00".
  static String hour(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  /// Compact counts: 980, 1.2k, 14k.
  static String count(int value) {
    if (value < 1000) return '$value';
    if (value < 10000) {
      final k = (value / 100).round() / 10;
      return '${k.toStringAsFixed(k.truncateToDouble() == k ? 0 : 1)}k';
    }
    return '${(value / 1000).round()}k';
  }

  /// "1 comment", "12 comments".
  static String plural(int value, String one, [String? many]) =>
      '${count(value)} ${value == 1 ? one : (many ?? '${one}s')}';
}
