import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/rules/emergency.dart';
import '../core/rules/points.dart';
import 'db.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

DateTime dayOf(DateTime local) => DateTime(local.year, local.month, local.day);
String dayKey(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

// ───────────────────────────── Tasks ─────────────────────────────

class TaskWithSteps {
  const TaskWithSteps(this.task, this.steps);
  final TaskRow task;
  final List<StepRow> steps;
  int get stepsDone => steps.where((s) => s.doneAt != null).length;
  StepRow? get currentStep => steps.where((s) => s.doneAt == null).firstOrNull;
}

class TasksRepo {
  TasksRepo(this.db);
  final AppDb db;

  /// All open tasks plus tasks done today, ordered for the list view.
  Stream<List<TaskRow>> watchAll() => (db.select(db.tasks)
        ..orderBy([
          (t) => OrderingTerm(expression: t.date, nulls: NullsOrder.last),
          (t) => OrderingTerm(expression: t.startAt, nulls: NullsOrder.last),
          (t) => OrderingTerm(expression: t.priority),
          (t) => OrderingTerm(expression: t.createdAt),
        ]))
      .watch();

  Stream<List<TaskRow>> watchDay(DateTime localDay) {
    final d = dayOf(localDay);
    return (db.select(db.tasks)
          ..where((t) => t.date.equals(d))
          ..orderBy([
            (t) => OrderingTerm(expression: t.startAt, nulls: NullsOrder.last),
            (t) => OrderingTerm(expression: t.priority),
          ]))
        .watch();
  }

  Stream<TaskWithSteps?> watchOne(String id) {
    final t = (db.select(db.tasks)..where((x) => x.id.equals(id))).watchSingleOrNull();
    return t.asyncMap((task) async {
      if (task == null) return null;
      final steps = await (db.select(db.taskSteps)
            ..where((s) => s.taskId.equals(id))
            ..orderBy([(s) => OrderingTerm(expression: s.position)]))
          .get();
      return TaskWithSteps(task, steps);
    });
  }

  Stream<List<StepRow>> watchSteps(String taskId) => (db.select(db.taskSteps)
        ..where((s) => s.taskId.equals(taskId))
        ..orderBy([(s) => OrderingTerm(expression: s.position)]))
      .watch();

  Future<TaskWithSteps?> getOne(String id) async {
    final task = await (db.select(db.tasks)..where((x) => x.id.equals(id))).getSingleOrNull();
    if (task == null) return null;
    final steps = await (db.select(db.taskSteps)
          ..where((s) => s.taskId.equals(id))
          ..orderBy([(s) => OrderingTerm(expression: s.position)]))
        .get();
    return TaskWithSteps(task, steps);
  }

  Future<String> add({
    required String title,
    int priority = 4,
    DateTime? date,
    DateTime? startAt,
    int? durationMin,
    String? note,
    bool focusable = true,
  }) async {
    final id = newId();
    final now = DateTime.now();
    await db.into(db.tasks).insert(TasksCompanion.insert(
          id: id,
          title: title,
          priority: Value(priority),
          date: Value(date == null ? (startAt == null ? null : dayOf(startAt)) : dayOf(date)),
          startAt: Value(startAt),
          durationMin: Value(durationMin),
          note: Value(note),
          focusable: Value(focusable),
          createdAt: now,
          updatedAt: now,
        ));
    return id;
  }

  Future<void> updateTask(String id, TasksCompanion c) =>
      (db.update(db.tasks)..where((t) => t.id.equals(id))).write(c.copyWith(updatedAt: Value(DateTime.now())));

  Future<void> setDone(String id, bool done) =>
      updateTask(id, TasksCompanion(doneAt: Value(done ? DateTime.now() : null)));

  /// E1 "Move to tomorrow": moves the date (and the time block, if any) by one day.
  Future<void> moveToTomorrow(String id) async {
    final t = await (db.select(db.tasks)..where((x) => x.id.equals(id))).getSingle();
    final today = dayOf(DateTime.now());
    final base = t.date ?? today;
    final target = base.isBefore(today) ? today : base;
    final tomorrow = DateTime(target.year, target.month, target.day + 1);
    final start = t.startAt;
    await updateTask(
      id,
      TasksCompanion(
        date: Value(tomorrow),
        startAt: Value(start == null ? null : DateTime(tomorrow.year, tomorrow.month, tomorrow.day, start.hour, start.minute)),
      ),
    );
  }

  Future<void> delete(String id) => (db.delete(db.tasks)..where((t) => t.id.equals(id))).go();

  Future<void> addStep(String taskId, String title) async {
    final max = await (db.selectOnly(db.taskSteps)
          ..addColumns([db.taskSteps.position.max()])
          ..where(db.taskSteps.taskId.equals(taskId)))
        .map((r) => r.read(db.taskSteps.position.max()))
        .getSingle();
    await db.into(db.taskSteps).insert(
          TaskStepsCompanion.insert(id: newId(), taskId: taskId, title: title, position: (max ?? -1) + 1),
        );
  }

  Future<void> setStepDone(String stepId, bool done) => (db.update(db.taskSteps)..where((s) => s.id.equals(stepId)))
      .write(TaskStepsCompanion(doneAt: Value(done ? DateTime.now() : null)));

  Future<void> deleteStep(String stepId) => (db.delete(db.taskSteps)..where((s) => s.id.equals(stepId))).go();

  Future<int> count() async => (await db.select(db.tasks).get()).length;
}

// ─────────────────────────── Sessions ────────────────────────────

class SessionsRepo {
  SessionsRepo(this.db);
  final AppDb db;

  Stream<List<SessionRunRow>> watchRange(DateTime fromLocal, DateTime toLocal) => (db.select(db.sessionRuns)
        ..where((s) => s.startedAt.isBiggerOrEqualValue(fromLocal) & s.startedAt.isSmallerThanValue(toLocal))
        ..orderBy([(s) => OrderingTerm(expression: s.startedAt)]))
      .watch();

  Stream<List<SessionRunRow>> watchAll() => db.select(db.sessionRuns).watch();

  Future<List<SessionRunRow>> all() => db.select(db.sessionRuns).get();

  Future<SessionRunRow?> active() =>
      (db.select(db.sessionRuns)..where((s) => s.endedAt.isNull() & s.stateJson.isNotNull())).getSingleOrNull();

  Future<void> insert(SessionRunsCompanion c) => db.into(db.sessionRuns).insert(c);

  Future<void> updateRun(String id, SessionRunsCompanion c) =>
      (db.update(db.sessionRuns)..where((s) => s.id.equals(id))).write(c);

  Future<SessionRunRow?> getRun(String id) => (db.select(db.sessionRuns)..where((s) => s.id.equals(id))).getSingleOrNull();

  /// Total focus minutes ever (planned + overtime), used for Flux.
  Stream<({int totalMin, bool hasCompleted})> watchFluxTotals() => db.select(db.sessionRuns).watch().map(totalsOf);

  static ({int totalMin, bool hasCompleted}) totalsOf(List<SessionRunRow> rows) {
    var sec = 0;
    var completed = false;
    for (final r in rows) {
      if (r.endedAt == null && r.stateJson != null) continue; // still running
      sec += r.focusedSec + r.overtimeSec;
      if (r.endReason != 'missed' && r.focusedSec >= 5 * 60) completed = true;
    }
    return (totalMin: sec ~/ 60, hasCompleted: completed);
  }

  // Emergency allowance
  Stream<List<EmergencyUseRow>> watchEmergencyUses() => db.select(db.emergencyUses).watch();

  Future<int> emergencyLeft(DateTime localNow) async {
    final uses = await (db.select(db.emergencyUses)..where((e) => e.kind.equals('unblock30'))).get();
    return EmergencyRules.usesLeft(localNow, uses.map((u) => u.usedAt));
  }

  Future<void> logEmergency(String runId, String kind) => db.into(db.emergencyUses).insert(
        EmergencyUsesCompanion.insert(id: newId(), sessionRunId: runId, usedAt: DateTime.now(), kind: kind),
      );

  // Points
  Stream<int> watchPoints() => db.select(db.pointsLedger).watch().map((r) => r.fold(0, (a, b) => a + b.amount));

  Future<void> addPoints(int amount, String reason, {String? refId}) async {
    if (amount == 0) return;
    await db.into(db.pointsLedger).insert(
          PointsLedgerCompanion.insert(id: newId(), at: DateTime.now(), amount: amount, reason: reason, refId: Value(refId)),
        );
  }

  /// +50 once per setup checklist item. Returns true when newly awarded.
  Future<bool> awardSetupItem(String item) async {
    final reason = 'setup:$item';
    final existing = await (db.select(db.pointsLedger)..where((p) => p.reason.equals(reason))).get();
    if (existing.isNotEmpty) return false;
    await addPoints(PointsRules.setupItem, reason);
    return true;
  }

  Stream<Set<String>> watchSetupDone() => (db.select(db.pointsLedger)..where((p) => p.reason.like('setup:%')))
      .watch()
      .map((rows) => rows.map((r) => r.reason.substring(6)).toSet());

  // Block events
  Future<void> logBlock({String? runId, required String platform, required String label, required String category}) =>
      db.into(db.blockEvents).insert(BlockEventsCompanion.insert(
            id: newId(),
            sessionRunId: Value(runId),
            platform: platform,
            targetLabel: label,
            category: category,
            at: DateTime.now(),
          ));

  Stream<List<BlockEventRow>> watchBlocks(DateTime fromLocal, DateTime toLocal) => (db.select(db.blockEvents)
        ..where((b) => b.at.isBiggerOrEqualValue(fromLocal) & b.at.isSmallerThanValue(toLocal)))
      .watch();

  Future<int> blocksForRun(String runId) async =>
      (await (db.select(db.blockEvents)..where((b) => b.sessionRunId.equals(runId))).get()).length;

  // Reflections
  Stream<ReflectionRow?> watchReflection(DateTime localDay) =>
      (db.select(db.reflections)..where((r) => r.date.equals(dayKey(localDay)))).watchSingleOrNull();

  Future<void> wrapDay(DateTime localDay, String? note) => db.into(db.reflections).insert(
        ReflectionsCompanion.insert(date: dayKey(localDay), note: Value(note), wrappedAt: DateTime.now()),
        mode: InsertMode.insertOrReplace,
      );
}

// ─────────────────────────── Schedules ───────────────────────────

class SchedulesRepo {
  SchedulesRepo(this.db);
  final AppDb db;

  Stream<List<ScheduleRow>> watchAll() =>
      (db.select(db.schedules)..orderBy([(s) => OrderingTerm(expression: s.startMinuteOfDay)])).watch();

  Future<List<ScheduleRow>> all() => db.select(db.schedules).get();

  Stream<ScheduleRow?> watchOne(String id) => (db.select(db.schedules)..where((s) => s.id.equals(id))).watchSingleOrNull();

  Future<ScheduleRow?> getOne(String id) => (db.select(db.schedules)..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<String> upsert(SchedulesCompanion c) async {
    final id = c.id.present ? c.id.value : newId();
    await db.into(db.schedules).insertOnConflictUpdate(
          c.copyWith(id: Value(id), createdAt: c.createdAt.present ? c.createdAt : Value(DateTime.now())),
        );
    return id;
  }

  Future<void> delete(String id) => (db.delete(db.schedules)..where((s) => s.id.equals(id))).go();
}

// ────────────────────────── Block lists ──────────────────────────

class BlockListWithTargets {
  const BlockListWithTargets(this.list, this.targets);
  final BlockListRow list;
  final List<BlockTargetRow> targets;
  int get count => targets.length;
}

class BlockListsRepo {
  BlockListsRepo(this.db);
  final AppDb db;

  Stream<List<BlockListWithTargets>> watchAll() {
    final lists = db.select(db.blockLists).watch();
    return lists.asyncMap((ls) async {
      final targets = await db.select(db.blockTargets).get();
      return [
        for (final l in ls) BlockListWithTargets(l, targets.where((t) => t.blockListId == l.id).toList()),
      ];
    });
  }

  Stream<List<BlockTargetRow>> watchTargets(String listId) =>
      (db.select(db.blockTargets)..where((t) => t.blockListId.equals(listId))).watch();

  Future<BlockListWithTargets?> getOne(String id) async {
    final l = await (db.select(db.blockLists)..where((x) => x.id.equals(id))).getSingleOrNull();
    if (l == null) return null;
    final t = await (db.select(db.blockTargets)..where((x) => x.blockListId.equals(id))).get();
    return BlockListWithTargets(l, t);
  }

  Future<BlockListWithTargets?> getDefault() async {
    final l = await (db.select(db.blockLists)..where((x) => x.isDefault.equals(true))).getSingleOrNull() ??
        await (db.select(db.blockLists)..limit(1)).getSingleOrNull();
    return l == null ? null : getOne(l.id);
  }

  /// Creates the default list once (from onboarding reasons).
  Future<String> ensureDefault({List<String> categories = const []}) async {
    final existing = await getDefault();
    if (existing != null) return existing.list.id;
    final id = newId();
    await db.into(db.blockLists).insert(BlockListsCompanion.insert(id: id, name: 'Distractions', isDefault: const Value(true)));
    for (final c in categories) {
      await setCategory(id, c, true);
    }
    return id;
  }

  Future<String> create(String name) async {
    final id = newId();
    await db.into(db.blockLists).insert(BlockListsCompanion.insert(id: id, name: name));
    return id;
  }

  Future<void> rename(String id, String name) =>
      (db.update(db.blockLists)..where((l) => l.id.equals(id))).write(BlockListsCompanion(name: Value(name)));

  Future<void> setCategory(String listId, String category, bool on) async {
    await (db.delete(db.blockTargets)
          ..where((t) => t.blockListId.equals(listId) & t.kind.equals('category') & t.value.equals(category)))
        .go();
    if (on) {
      await db.into(db.blockTargets).insert(BlockTargetsCompanion.insert(
            id: newId(),
            blockListId: listId,
            platform: 'any',
            kind: 'category',
            value: category,
            label: category,
          ));
    }
  }

  Future<void> setApp(String listId, {required String platform, required String value, required String label, required bool on}) async {
    await (db.delete(db.blockTargets)
          ..where((t) => t.blockListId.equals(listId) & t.kind.equals('app') & t.value.equals(value)))
        .go();
    if (on) {
      await db.into(db.blockTargets).insert(BlockTargetsCompanion.insert(
            id: newId(),
            blockListId: listId,
            platform: platform,
            kind: 'app',
            value: value,
            label: label,
          ));
    }
  }
}

/// Meeting transcripts (PRD 12). Notes are made from the transcript when shown.
class MeetingsRepo {
  MeetingsRepo(this.db);
  final AppDb db;

  Stream<List<MeetingRow>> watchAll() =>
      (db.select(db.meetings)..orderBy([(m) => OrderingTerm(expression: m.at, mode: OrderingMode.desc)])).watch();

  Stream<MeetingRow?> watchOne(String id) => (db.select(db.meetings)..where((m) => m.id.equals(id))).watchSingleOrNull();

  Future<String> add({required String title, required DateTime at, required String transcript}) async {
    final id = newId();
    final now = DateTime.now();
    await db.into(db.meetings).insert(MeetingsCompanion.insert(id: id, title: title, at: at, transcript: transcript, createdAt: now, updatedAt: now));
    return id;
  }

  Future<void> rename(String id, String title) => (db.update(db.meetings)..where((m) => m.id.equals(id)))
      .write(MeetingsCompanion(title: Value(title), updatedAt: Value(DateTime.now())));

  /// Remembers which action items became tasks, so they show as added.
  Future<void> markAdded(String id, Iterable<String> titles) async {
    final row = await (db.select(db.meetings)..where((m) => m.id.equals(id))).getSingle();
    final all = {...(jsonDecode(row.addedJson) as List).cast<String>(), ...titles}.toList();
    await (db.update(db.meetings)..where((m) => m.id.equals(id)))
        .write(MeetingsCompanion(addedJson: Value(jsonEncode(all)), updatedAt: Value(DateTime.now())));
  }

  Future<void> delete(String id) => (db.delete(db.meetings)..where((m) => m.id.equals(id))).go();
}
