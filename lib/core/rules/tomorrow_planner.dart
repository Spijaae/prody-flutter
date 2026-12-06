/// Next-day suggestions (PRD 2.1), worked out on the device from what you planned and did.
/// No network and no model: a handful of plain rules that are easy to trust and to test.
library;

/// What the planner needs to know about one task.
class PlanTask {
  const PlanTask({
    required this.id,
    required this.title,
    required this.priority,
    this.date,
    this.doneAt,
    this.durationMin,
    this.stepsTotal = 0,
    this.stepsDone = 0,
    this.nextStep,
    this.focusedMinToday = 0,
  });

  final String id;
  final String title;
  final int priority;

  /// Local day the task belongs to (midnight), or null for "someday".
  final DateTime? date;
  final DateTime? doneAt;
  final int? durationMin;
  final int stepsTotal;
  final int stepsDone;
  final String? nextStep;
  final int focusedMinToday;

  bool get done => doneAt != null;
}

enum SuggestionKind { carryOver, overdue, recurring, followUp }

class Suggestion {
  const Suggestion({
    required this.kind,
    required this.title,
    required this.reason,
    required this.priority,
    required this.score,
    this.durationMin,
    this.taskId,
    this.selected = false,
  });

  final SuggestionKind kind;
  final String title;

  /// One short line: why this is suggested ("2 of 4 steps done · next: Tokens").
  final String reason;
  final int priority;
  final int? durationMin;
  final int score;

  /// Set when the suggestion moves an existing task; null when it creates a new one.
  final String? taskId;

  /// Ticked by default.
  final bool selected;

  Suggestion copyWith({bool? selected}) => Suggestion(
        kind: kind,
        title: title,
        reason: reason,
        priority: priority,
        score: score,
        durationMin: durationMin,
        taskId: taskId,
        selected: selected ?? this.selected,
      );
}

class TomorrowPlan {
  const TomorrowPlan({required this.items, required this.usualFocusMin, required this.restDay});
  final List<Suggestion> items;

  /// Average focus on days you focused in the last two weeks (0 = no history yet).
  final int usualFocusMin;
  final bool restDay;

  /// Minutes the ticked items add up to (unknown lengths count as [TomorrowPlanner.defaultMin]).
  int plannedMin([Iterable<Suggestion>? picked]) =>
      (picked ?? items.where((s) => s.selected)).fold(0, (a, s) => a + (s.durationMin ?? TomorrowPlanner.defaultMin));
}

abstract final class TomorrowPlanner {
  static const maxItems = 6;
  static const defaultMin = 30;
  static const _weekdays = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];

  /// [tasks]: everything dated in the last 4 weeks up to tomorrow (done or not).
  /// [focusByDay]: focused minutes per local day, for the usual-day size.
  static TomorrowPlan suggest({
    required DateTime now,
    required List<PlanTask> tasks,
    Map<DateTime, int> focusByDay = const {},
    bool tomorrowIsRestDay = false,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final usual = usualFocus(today, focusByDay);

    // Anything already planned (or still open) for tomorrow is not suggested again.
    final planned = {
      for (final t in tasks)
        if (t.date != null && !t.date!.isBefore(tomorrow)) norm(t.title),
    };
    final taken = <String>{
      ...planned,
      for (final t in tasks)
        if (!t.done && t.date != null && !t.date!.isAfter(today)) norm(t.title),
    };

    final out = <Suggestion>[];

    // 1. Carry over what is still open today, and 2. what is overdue.
    for (final t in tasks) {
      if (t.done || t.date == null || !t.date!.isBefore(tomorrow) || planned.contains(norm(t.title))) continue;
      final isToday = t.date == today;
      final started = t.stepsDone > 0 || t.focusedMinToday > 0;
      final reason = switch (t) {
        _ when t.stepsTotal > 0 && t.stepsDone > 0 =>
          '${t.stepsDone} of ${t.stepsTotal} steps done${t.nextStep == null ? '' : ' · next: ${t.nextStep}'}',
        _ when t.focusedMinToday > 0 => 'Started today · ${t.focusedMinToday} min in',
        _ when isToday => 'Not done today',
        _ => 'Overdue by ${_days(today.difference(t.date!).inDays)}',
      };
      final base = isToday ? 100 : 90;
      out.add(Suggestion(
        kind: isToday ? SuggestionKind.carryOver : SuggestionKind.overdue,
        title: t.title,
        reason: reason,
        priority: t.priority,
        durationMin: _left(t),
        taskId: t.id,
        score: base + (5 - t.priority) * 10 + (started ? 15 : 0),
        selected: !tomorrowIsRestDay && (t.priority <= 2 || started),
      ));
    }

    // 3. Habits: the same task done on this weekday before, or on most recent days.
    final doneDays = <String, Set<DateTime>>{};
    final latest = <String, PlanTask>{};
    for (final t in tasks) {
      if (!t.done || t.date == null || t.date!.isAfter(today)) continue;
      final k = norm(t.title);
      (doneDays[k] ??= {}).add(t.date!);
      final prev = latest[k];
      if (prev == null || t.date!.isAfter(prev.date!)) latest[k] = t;
    }
    final weekAgo = today.subtract(const Duration(days: 6));
    for (final MapEntry(key: k, value: days) in doneDays.entries) {
      if (taken.contains(k)) continue;
      final sameWeekday = days.where((d) => d.weekday == tomorrow.weekday).length;
      final lastWeek = days.where((d) => !d.isBefore(weekAgo)).length;
      String? reason;
      var strong = false;
      if (lastWeek >= 4) {
        reason = "You've done this $lastWeek of the last 7 days";
        strong = lastWeek >= 5;
      } else if (sameWeekday >= 2) {
        reason = 'You usually do this on ${_weekdays[tomorrow.weekday - 1]}';
        strong = sameWeekday >= 3;
      }
      if (reason == null) continue;
      final t = latest[k]!;
      taken.add(k);
      out.add(Suggestion(
        kind: SuggestionKind.recurring,
        title: t.title,
        reason: reason,
        priority: t.priority,
        durationMin: t.durationMin,
        score: 60 + (5 - t.priority) * 10 + (strong ? 10 : 0),
        selected: !tomorrowIsRestDay && strong,
      ));
    }

    // 4. Follow-ups: the natural next step after something finished today.
    for (final t in tasks) {
      if (!t.done || t.date != today) continue;
      final next = followUpOf(t.title);
      if (next == null || taken.contains(norm(next))) continue;
      taken.add(norm(next));
      out.add(Suggestion(
        kind: SuggestionKind.followUp,
        title: next,
        reason: 'Follows "${t.title}", done today',
        priority: t.priority,
        durationMin: null,
        score: 50 + (5 - t.priority) * 10,
      ));
    }

    out.sort((a, b) => b.score.compareTo(a.score));
    final items = out.take(maxItems).toList();
    return TomorrowPlan(items: _fit(items, usual), usualFocusMin: usual, restDay: tomorrowIsRestDay);
  }

  /// Unticks the lowest-ranked ticked items until the plan fits a usual day (keeps at least one).
  static List<Suggestion> _fit(List<Suggestion> items, int usual) {
    if (usual <= 0) return items;
    final res = [...items];
    int sum() => res.where((s) => s.selected).fold(0, (a, s) => a + (s.durationMin ?? defaultMin));
    for (var i = res.length - 1; i >= 0 && sum() > usual; i--) {
      if (!res[i].selected || res.where((s) => s.selected).length <= 1) continue;
      res[i] = res[i].copyWith(selected: false);
    }
    return res;
  }

  /// Average focused minutes over the days you focused in the 14 days before [today].
  static int usualFocus(DateTime today, Map<DateTime, int> focusByDay) {
    final from = today.subtract(const Duration(days: 14));
    final days = focusByDay.entries.where((e) => !e.key.isBefore(from) && e.key.isBefore(today) && e.value > 0).toList();
    if (days.isEmpty) return 0;
    return days.fold(0, (a, e) => a + e.value) ~/ days.length;
  }

  /// "Draft launch email" → "Review launch email"; "Call Rhea" → "Send follow-up to Rhea".
  static String? followUpOf(String title) {
    final t = title.trim();
    final lower = t.toLowerCase();
    for (final (prefix, next) in _followUps) {
      if (lower.startsWith('$prefix ') && t.length > prefix.length + 1) {
        return '$next ${t.substring(prefix.length + 1).trim()}';
      }
    }
    return null;
  }

  static const _followUps = [
    ('meeting with', 'Send follow-up to'),
    ('call with', 'Send follow-up to'),
    ('interview', 'Write up notes on'),
    ('draft', 'Review'),
    ('write', 'Review'),
    ('design', 'Get feedback on'),
    ('call', 'Send follow-up to'),
    ('meet', 'Send follow-up to'),
    ('submit', 'Check status of'),
    ('apply for', 'Check status of'),
  ];

  static String norm(String s) => s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Time left: the planned length scaled by the steps still open.
  static int? _left(PlanTask t) {
    final d = t.durationMin;
    if (d == null || t.stepsTotal == 0 || t.stepsDone == 0) return d;
    final left = (d * (t.stepsTotal - t.stepsDone) / t.stepsTotal).round();
    return left < 5 ? 5 : left;
  }

  static String _days(int n) => n == 1 ? '1 day' : '$n days';
}
