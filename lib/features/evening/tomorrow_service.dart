import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/rules/tomorrow_planner.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../data/repos.dart';

/// Reads the last four weeks of tasks and focus, and asks [TomorrowPlanner] for tomorrow.
/// Loaded once when the evening screen opens, so the list stays put while you tick it.
final tomorrowPlanProvider = FutureProvider.autoDispose<TomorrowPlan>((ref) async {
  final db = ref.read(dbProvider);
  final settings = ref.read(appSettingsProvider);
  final now = DateTime.now();
  return loadTomorrowPlan(db, now, tomorrowIsRestDay: settings.isRestDay(now.add(const Duration(days: 1))));
});

Future<TomorrowPlan> loadTomorrowPlan(AppDb db, DateTime now, {bool tomorrowIsRestDay = false}) async {
  final today = dayOf(now);
  final from = today.subtract(const Duration(days: 28));
  final afterTomorrow = DateTime(today.year, today.month, today.day + 2);

  final rows = await (db.select(db.tasks)..where((t) => t.date.isBiggerOrEqualValue(from) & t.date.isSmallerThanValue(afterTomorrow))).get();
  final ids = rows.map((t) => t.id).toList();
  final steps = ids.isEmpty
      ? const <StepRow>[]
      : await (db.select(db.taskSteps)
            ..where((s) => s.taskId.isIn(ids))
            ..orderBy([(s) => OrderingTerm(expression: s.position)]))
          .get();
  final runs = await (db.select(db.sessionRuns)..where((r) => r.startedAt.isBiggerOrEqualValue(today.subtract(const Duration(days: 15))))).get();

  final focusedToday = <String, int>{};
  final focusByDay = <DateTime, int>{};
  for (final r in runs) {
    final min = (r.focusedSec + r.overtimeSec) ~/ 60;
    final d = dayOf(r.startedAt.toLocal());
    focusByDay[d] = (focusByDay[d] ?? 0) + min;
    if (d == today && r.taskId != null) focusedToday[r.taskId!] = (focusedToday[r.taskId!] ?? 0) + min;
  }

  final tasks = [
    for (final t in rows)
      () {
        final own = steps.where((s) => s.taskId == t.id).toList();
        return PlanTask(
          id: t.id,
          title: t.title,
          priority: t.priority,
          date: t.date == null ? null : dayOf(t.date!.toLocal()),
          doneAt: t.doneAt,
          durationMin: t.durationMin,
          stepsTotal: own.length,
          stepsDone: own.where((s) => s.doneAt != null).length,
          nextStep: own.where((s) => s.doneAt == null).firstOrNull?.title,
          focusedMinToday: focusedToday[t.id] ?? 0,
        );
      }(),
  ];
  return TomorrowPlanner.suggest(now: now, tasks: tasks, focusByDay: focusByDay, tomorrowIsRestDay: tomorrowIsRestDay);
}

/// Applies the ticked suggestions: moves existing tasks, creates the new ones.
Future<int> applyTomorrowPlan(TasksRepo repo, Iterable<Suggestion> picked, DateTime now) async {
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  var n = 0;
  for (final s in picked) {
    if (s.taskId != null) {
      await repo.moveToTomorrow(s.taskId!);
    } else {
      await repo.add(title: s.title, priority: s.priority, date: tomorrow, durationMin: s.durationMin);
    }
    n++;
  }
  return n;
}
