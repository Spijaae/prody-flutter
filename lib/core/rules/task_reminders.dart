/// Task reminders (PRD 2.2): a task with a start time gets one notification,
/// [leadMin] minutes before it starts (or at the start when the lead is 0 or already past).
library;

class ReminderTask {
  const ReminderTask({required this.id, required this.title, this.startAt, this.durationMin, this.done = false, this.focusable = true});
  final String id;
  final String title;
  final DateTime? startAt;
  final int? durationMin;
  final bool done;
  final bool focusable;
}

class PlannedReminder {
  const PlannedReminder({required this.id, required this.at, required this.title, required this.body, required this.payload});
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final String payload;
}

abstract final class TaskReminderRules {
  /// Notification ids for task reminders live in [idBase, idBase + idSpan).
  static const idBase = 2000000;
  static const idSpan = 1000000;

  static bool isTaskReminderId(int id) => id >= idBase && id < idBase + idSpan;

  /// Stable per task and start time, so editing the time replaces the old reminder.
  static int idFor(String taskId, DateTime startAt) {
    var h = 0x811c9dc5; // FNV-1a: stable across runs, unlike Object.hash.
    for (final c in '$taskId@${startAt.millisecondsSinceEpoch}'.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return idBase + h % idSpan;
  }

  /// Reminders for open tasks that start after [now] and within [horizon].
  static List<PlannedReminder> plan({
    required List<ReminderTask> tasks,
    required DateTime now,
    required int leadMin,
    Duration horizon = const Duration(days: 7),
    required String Function(DateTime) hm,
  }) {
    final out = <PlannedReminder>[];
    for (final t in tasks) {
      final start = t.startAt;
      if (t.done || start == null || !start.isAfter(now) || start.isAfter(now.add(horizon))) continue;
      final early = start.subtract(Duration(minutes: leadMin));
      final ahead = leadMin > 0 && early.isAfter(now);
      final end = t.durationMin == null ? null : start.add(Duration(minutes: t.durationMin!));
      final when = end == null ? hm(start) : '${hm(start)}–${hm(end)}';
      out.add(PlannedReminder(
        id: idFor(t.id, start),
        at: ahead ? early : start,
        title: ahead ? '${t.title} in $leadMin min' : 'Time for ${t.title}',
        body: t.focusable ? '$when · Tap to start focusing.' : '$when · Tap to open it.',
        payload: 'task:${t.id}',
      ));
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }
}
