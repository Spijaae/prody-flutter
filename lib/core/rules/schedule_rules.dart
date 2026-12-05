/// Repeating scheduled sessions (PRD §3.1, §3.7, §6). Pure Dart.
abstract final class ScheduleRules {
  static int bitFor(int weekday) => 1 << (weekday - 1); // Mon=1 … Sun=64

  static bool runsOn(int weekdaysMask, DateTime localDay) => weekdaysMask & bitFor(localDay.weekday) != 0;

  /// Start times (local) of a schedule between [fromLocal] (inclusive) and [toLocal] (exclusive).
  static List<DateTime> occurrences({
    required int weekdaysMask,
    required int startMinuteOfDay,
    required DateTime fromLocal,
    required DateTime toLocal,
    int restDaysMask = 0,
  }) {
    final out = <DateTime>[];
    var d = DateTime(fromLocal.year, fromLocal.month, fromLocal.day);
    while (d.isBefore(toLocal)) {
      if (runsOn(weekdaysMask, d) && restDaysMask & bitFor(d.weekday) == 0) {
        final t = DateTime(d.year, d.month, d.day, startMinuteOfDay ~/ 60, startMinuteOfDay % 60);
        if (!t.isBefore(fromLocal) && t.isBefore(toLocal)) out.add(t);
      }
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return out;
  }

  /// True when an occurrence at [start] is missed: start passed, no run started for it
  /// within its window, and it's not a rest day.
  static bool isMissed({
    required DateTime start,
    required int durationMin,
    required DateTime now,
    required Iterable<DateTime> runStartsForSchedule,
    int graceMin = 10,
  }) {
    if (now.isBefore(start.add(Duration(minutes: graceMin)))) return false;
    final windowEnd = start.add(Duration(minutes: durationMin));
    return !runStartsForSchedule.any((r) => !r.isBefore(start.subtract(const Duration(minutes: 30))) && r.isBefore(windowEnd));
  }

  /// Rest days: at most 2 per week.
  static int toggleRestDay(int mask, int weekday) {
    final bit = bitFor(weekday);
    if (mask & bit != 0) return mask & ~bit;
    final count = List.generate(7, (i) => mask & (1 << i) != 0 ? 1 : 0).fold<int>(0, (a, b) => a + b);
    if (count >= 2) return mask;
    return mask | bit;
  }

  /// Stable notification id for a schedule occurrence.
  static int notifId(String scheduleId, DateTime start, {required bool reminder}) {
    final h = Object.hash(scheduleId, start.year, start.month, start.day, reminder);
    return 10000 + (h & 0x3FFFFFFF) % 1000000;
  }
}
