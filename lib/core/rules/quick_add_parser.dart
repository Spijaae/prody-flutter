/// Local, rule-based quick-add parser for B3.
/// "tomorrow 3pm 45m p1 Design System" → date, time, duration, priority, title.
/// Every recognised token becomes a chip the user can tap to fix.
class QuickAddResult {
  const QuickAddResult({
    required this.title,
    this.date,
    this.hour,
    this.minute,
    this.durationMin,
    this.priority,
  });

  final String title;
  final DateTime? date; // local date only (00:00)
  final int? hour;
  final int? minute;
  final int? durationMin;
  final int? priority; // 1–4

  /// Start time if both a date (defaults to today) and a time were given.
  DateTime? startAt(DateTime localNow) {
    if (hour == null) return null;
    final d = date ?? DateTime(localNow.year, localNow.month, localNow.day);
    return DateTime(d.year, d.month, d.day, hour!, minute ?? 0);
  }
}

abstract final class QuickAddParser {
  static const _weekdays = {
    'mon': 1, 'monday': 1, 'tue': 2, 'tues': 2, 'tuesday': 2, 'wed': 3, 'wednesday': 3,
    'thu': 4, 'thur': 4, 'thurs': 4, 'thursday': 4, 'fri': 5, 'friday': 5,
    'sat': 6, 'saturday': 6, 'sun': 7, 'sunday': 7,
  };

  static final _priority = RegExp(r'^p([1-4])$', caseSensitive: false);
  static final _duration = RegExp(r'^(\d{1,3})\s*(m|min|mins|h|hr|hrs)$', caseSensitive: false);
  static final _hm = RegExp(r'^(\d{1,2})h(\d{2})m?$', caseSensitive: false); // 1h30
  static final _time12 = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$', caseSensitive: false);
  static final _time24 = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$');

  static QuickAddResult parse(String input, DateTime localNow) {
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final words = input.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final titleWords = <String>[];
    DateTime? date;
    int? hour, minute, duration, priority;

    for (final raw in words) {
      final w = raw.toLowerCase();

      final pm = priority == null ? _priority.firstMatch(w) : null;
      if (pm != null) {
        priority = int.parse(pm.group(1)!);
        continue;
      }

      if (date == null && (w == 'today' || w == 'tod')) {
        date = today;
        continue;
      }
      if (date == null && (w == 'tomorrow' || w == 'tmrw' || w == 'tmr')) {
        date = DateTime(today.year, today.month, today.day + 1);
        continue;
      }
      final wd = date == null ? _weekdays[w] : null;
      if (wd != null) {
        var diff = wd - today.weekday;
        if (diff <= 0) diff += 7; // next occurrence, never today
        date = DateTime(today.year, today.month, today.day + diff);
        continue;
      }

      if (duration == null) {
        final hm = _hm.firstMatch(w);
        if (hm != null) {
          duration = int.parse(hm.group(1)!) * 60 + int.parse(hm.group(2)!);
          continue;
        }
        final dm = _duration.firstMatch(w);
        if (dm != null) {
          final n = int.parse(dm.group(1)!);
          duration = dm.group(2)!.startsWith('h') ? n * 60 : n;
          continue;
        }
      }

      if (hour == null) {
        final t12 = _time12.firstMatch(w);
        if (t12 != null) {
          final h = int.parse(t12.group(1)!);
          final mm = int.tryParse(t12.group(2) ?? '') ?? 0;
          final isPm = t12.group(3)! == 'pm';
          if (h >= 1 && h <= 12 && mm < 60) {
            final h0 = h == 12 ? 0 : h;
            hour = isPm ? h0 + 12 : h0;
            minute = mm;
            continue;
          }
        }
        final t24 = _time24.firstMatch(w);
        if (t24 != null) {
          hour = int.parse(t24.group(1)!);
          minute = int.parse(t24.group(2)!);
          continue;
        }
      }

      titleWords.add(raw);
    }

    return QuickAddResult(
      title: titleWords.join(' '),
      date: date,
      hour: hour,
      minute: minute,
      durationMin: duration,
      priority: priority,
    );
  }
}
