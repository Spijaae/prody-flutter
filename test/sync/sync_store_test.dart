import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/repos.dart';
import 'package:prody/sync/sync_store.dart';

/// Two devices: [a] = phone, [b] = laptop. [pass] sends everything one has to the other.
Future<int> pass(AppDb from, AppDb to) async => SyncStore.apply(to, SyncStore.decode(SyncStore.encode(await SyncStore.changesSince(from, 0))));

Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late AppDb a, b;
  setUp(() {
    a = AppDb(NativeDatabase.memory());
    b = AppDb(NativeDatabase.memory());
  });
  tearDown(() async {
    await a.close();
    await b.close();
  });

  Future<List<String>> titles(AppDb db) async => [for (final t in await db.select(db.tasks).get()) t.title]..sort();

  test('a new task with steps arrives on the other device', () async {
    final id = await TasksRepo(a).add(title: 'Design tokens', priority: 1, date: DateTime(2026, 1, 5));
    await TasksRepo(a).addStep(id, 'Colours');
    expect(await pass(a, b), 2);
    final t = await TasksRepo(b).getOne(id);
    expect(t!.task.title, 'Design tokens');
    expect(t.task.date, DateTime(2026, 1, 5));
    expect(t.steps.single.title, 'Colours');
    // Nothing applied twice.
    expect(await pass(a, b), 0);
  });

  test('both edit the same task: the later edit wins on both', () async {
    final id = await TasksRepo(a).add(title: 'Report');
    await pass(a, b);
    await tick();
    await TasksRepo(a).updateTask(id, const TasksCompanion(title: Value('Report (phone)')));
    await tick();
    await TasksRepo(b).updateTask(id, const TasksCompanion(title: Value('Report (laptop)')));
    await pass(a, b);
    await pass(b, a);
    expect(await titles(a), ['Report (laptop)']);
    expect(await titles(b), ['Report (laptop)']);
  });

  test('deletes travel too, and take the steps with them', () async {
    final id = await TasksRepo(a).add(title: 'Old');
    await TasksRepo(a).addStep(id, 'S1');
    await pass(a, b);
    await tick();
    await TasksRepo(b).delete(id);
    await pass(b, a);
    expect(await titles(a), isEmpty);
    expect(await a.select(a.taskSteps).get(), isEmpty);
  });

  test('separate data on each device merges into both', () async {
    await TasksRepo(a).add(title: 'Phone task');
    await TasksRepo(b).add(title: 'Laptop task');
    await pass(a, b);
    await pass(b, a);
    expect(await titles(a), ['Laptop task', 'Phone task']);
    expect(await titles(b), ['Laptop task', 'Phone task']);
  });

  test('a running focus session stays on its device until it ends', () async {
    final now = DateTime(2026, 1, 5, 9);
    await SessionsRepo(a).insert(SessionRunsCompanion.insert(id: 'r1', plannedMin: 45, startedAt: now, stateJson: const Value('{}')));
    await pass(a, b);
    expect(await b.select(b.sessionRuns).get(), isEmpty);
    await tick();
    await SessionsRepo(a).updateRun('r1', SessionRunsCompanion(endedAt: Value(now.add(const Duration(minutes: 45))), focusedSec: const Value(2700)));
    await pass(a, b);
    expect((await b.select(b.sessionRuns).getSingle()).focusedSec, 2700);
  });

  test('a step for a task deleted here is dropped, not a crash', () async {
    final id = await TasksRepo(a).add(title: 'T');
    await pass(a, b);
    await tick();
    await TasksRepo(a).addStep(id, 'Late step'); // phone adds a step…
    await tick();
    await TasksRepo(b).delete(id); // …laptop deletes the task, later.
    // The laptop receives only the step (the task insert is older than its delete).
    await pass(a, b);
    expect(await b.select(b.taskSteps).get(), isEmpty);
    expect(await titles(b), isEmpty);
  });

  test('stream listeners see synced rows', () async {
    final seen = <int>[];
    final sub = TasksRepo(b).watchAll().listen((l) => seen.add(l.length));
    await tick();
    await TasksRepo(a).add(title: 'Live');
    await pass(a, b);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(seen.last, 1);
    await sub.cancel();
  });
}
