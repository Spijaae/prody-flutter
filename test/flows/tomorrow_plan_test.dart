import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/tomorrow_planner.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/repos.dart';
import 'package:prody/features/evening/tomorrow_service.dart';

void main() {
  test('evening plan: loads from the database, wrap-up moves and creates tasks', () async {
    final db = AppDb(NativeDatabase.memory());
    final repo = TasksRepo(db);
    final now = DateTime.now();
    final today = dayOf(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);

    final open = await repo.add(title: 'Design tokens', priority: 1, date: today, durationMin: 40);
    await repo.addStep(open, 'Colours');
    await repo.addStep(open, 'Type');
    final drafted = await repo.add(title: 'Draft launch email', priority: 2, date: today);
    await repo.setDone(drafted, true);
    await repo.add(title: 'Already tomorrow', date: tomorrow);
    // An old task that's long gone: ignored (more than four weeks ago).
    final old = await repo.add(title: 'Ancient', date: today.subtract(const Duration(days: 40)));
    await repo.updateTask(old, const TasksCompanion(priority: Value(1)));

    final plan = await loadTomorrowPlan(db, now);
    expect(plan.items.map((s) => s.title), ['Design tokens', 'Review launch email']);
    final carry = plan.items.first;
    expect(carry.kind, SuggestionKind.carryOver);
    expect(carry.selected, isTrue);

    final n = await applyTomorrowPlan(repo, plan.items, now);
    expect(n, 2);
    final tmr = await (db.select(db.tasks)..where((t) => t.date.equals(tomorrow))).get();
    expect(tmr.map((t) => t.title).toSet(), {'Design tokens', 'Review launch email', 'Already tomorrow'});
    expect(tmr.firstWhere((t) => t.title == 'Design tokens').id, open, reason: 'moved, not copied');
    await db.close();
  });
}
