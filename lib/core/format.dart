import 'package:intl/intl.dart';

/// Display helpers (24-hour clock, as in the Figma screens).
abstract final class Fmt {
  static String hm(DateTime t) => DateFormat('HH:mm').format(t);

  static String hmOfMinute(int minuteOfDay) =>
      '${(minuteOfDay ~/ 60).toString().padLeft(2, '0')}:${(minuteOfDay % 60).toString().padLeft(2, '0')}';

  /// "45 min", "1h 30m", "2h".
  static String duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  /// Short "45m" for meta lines.
  static String durShort(int minutes) => minutes < 60 ? '${minutes}m' : duration(minutes);

  /// "2h 15m" for big totals.
  static String total(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '${m}m';
    return '${h}h ${m}m';
  }

  /// mm:ss or h:mm:ss for the running timer.
  static String clock(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  static String dayMonth(DateTime d) => DateFormat('d MMM').format(d);
  static String weekdayDayMonth(DateTime d) => DateFormat('EEEE d MMMM').format(d);
  static String month(DateTime d) => DateFormat('MMMM').format(d);
  static String weekdayShort(DateTime d) => DateFormat('E').format(d);

  static String greeting(DateTime now) {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  /// Relative day label: Today / Tomorrow / Yesterday / weekday / date.
  static String relDay(DateTime day, DateTime now) {
    final d = DateTime(day.year, day.month, day.day);
    final t = DateTime(now.year, now.month, now.day);
    final diff = d.difference(t).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    if (diff > 1 && diff < 7) return DateFormat('EEEE').format(d);
    return dayMonth(d);
  }

  static const weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// "Weekdays", "Every day", "Mon, Wed".
  static String weekdays(int mask) {
    if (mask == 0x7F) return 'Every day';
    if (mask == 0x1F) return 'Weekdays';
    if (mask == 0x60) return 'Weekends';
    return [for (var i = 0; i < 7; i++) if (mask & (1 << i) != 0) weekdayNames[i]].join(', ');
  }
}
