import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../sync/sync_store.dart';

part 'db.g.dart';

// Tables follow docs/data-model.md. IDs are text UUIDs. Times are DateTime (drift stores UTC epoch).

@DataClassName('TaskRow')
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  IntColumn get priority => integer().withDefault(const Constant(4))();

  /// Local day the task belongs to (midnight). Null = no date ("someday").
  DateTimeColumn get date => dateTime().nullable()();
  DateTimeColumn get startAt => dateTime().nullable()();
  IntColumn get durationMin => integer().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get focusable => boolean().withDefault(const Constant(true))();
  DateTimeColumn get doneAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('StepRow')
class TaskSteps extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  IntColumn get position => integer()();
  DateTimeColumn get doneAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ScheduleRow')
class Schedules extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text().withDefault(const Constant('work'))(); // personal | work
  IntColumn get startMinuteOfDay => integer()();
  IntColumn get durationMin => integer()();
  IntColumn get weekdays => integer()(); // bitmask Mon=1 … Sun=64
  TextColumn get blockListId => text().nullable()();
  IntColumn get reminderLeadMin => integer().withDefault(const Constant(5))();
  TextColumn get note => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SessionRunRow')
class SessionRuns extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().nullable()();
  TextColumn get scheduleId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant('Focus'))();
  IntColumn get plannedMin => integer()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  IntColumn get focusedSec => integer().withDefault(const Constant(0))();
  IntColumn get overtimeSec => integer().withDefault(const Constant(0))();
  IntColumn get breakSec => integer().withDefault(const Constant(0))();
  TextColumn get endReason => text().nullable()(); // completed | stoppedEarly | emergencyEnd | capReached | missed
  IntColumn get mood => integer().nullable()(); // 1 hard, 2 okay, 3 great
  IntColumn get pointsEarned => integer().withDefault(const Constant(0))();
  IntColumn get stepsDone => integer().withDefault(const Constant(0))();
  TextColumn get stateJson => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('EmergencyUseRow')
class EmergencyUses extends Table {
  TextColumn get id => text()();
  TextColumn get sessionRunId => text()();
  DateTimeColumn get usedAt => dateTime()();
  TextColumn get kind => text()(); // unblock30 | endSession

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BlockListRow')
class BlockLists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BlockTargetRow')
class BlockTargets extends Table {
  TextColumn get id => text()();
  TextColumn get blockListId => text().references(BlockLists, #id, onDelete: KeyAction.cascade)();
  TextColumn get platform => text()(); // android | windows | ios | any
  TextColumn get kind => text()(); // category | app
  TextColumn get value => text()(); // category key, package name or exe name
  TextColumn get label => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BlockEventRow')
class BlockEvents extends Table {
  TextColumn get id => text()();
  TextColumn get sessionRunId => text().nullable()();
  TextColumn get platform => text()();
  TextColumn get targetLabel => text()();
  TextColumn get category => text()();
  DateTimeColumn get at => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PointsRow')
class PointsLedger extends Table {
  TextColumn get id => text()();
  DateTimeColumn get at => dateTime()();
  IntColumn get amount => integer()();
  TextColumn get reason => text()(); // focus | overtime | setup:<item>
  TextColumn get refId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ReflectionRow')
class Reflections extends Table {
  TextColumn get date => text()(); // yyyy-MM-dd local
  TextColumn get note => text().nullable()();
  DateTimeColumn get wrappedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {date};
}

/// Meeting notes (PRD 12): the transcript is kept; notes are made from it on the device.
@DataClassName('MeetingRow')
class Meetings extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  DateTimeColumn get at => dateTime()();
  TextColumn get transcript => text()();

  /// JSON list of action-item titles already added to tasks.
  TextColumn get addedJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()(); // JSON-encoded

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [
  Tasks,
  TaskSteps,
  Schedules,
  SessionRuns,
  EmergencyUses,
  BlockLists,
  BlockTargets,
  BlockEvents,
  PointsLedger,
  Reflections,
  Meetings,
  Settings,
])
class AppDb extends _$AppDb {
  AppDb([QueryExecutor? e])
      : super(e ??
            driftDatabase(
              name: 'prody',
              // Web: SQLite runs from web/sqlite3.wasm in drift's worker, stored in the browser.
              web: DriftWebOptions(sqlite3Wasm: Uri.parse('sqlite3.wasm'), driftWorker: Uri.parse('drift_worker.js')),
            ));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(meetings);
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          // Change tracking for Wi-Fi sync (idempotent; also stamps rows from before it existed).
          await SyncStore.install(this);
        },
      );

  /// All table names, for export/import.
  List<TableInfo<Table, Object?>> get exportTables => [
        tasks,
        taskSteps,
        schedules,
        sessionRuns,
        emergencyUses,
        blockLists,
        blockTargets,
        blockEvents,
        pointsLedger,
        reflections,
        meetings,
        settings,
      ];
}
