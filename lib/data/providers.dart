import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/rules/flux.dart';
import '../core/theme/phase.dart';
import 'db.dart';
import 'repos.dart';
import 'settings_repo.dart';

/// Overridden in main() with the opened database (and with an in-memory one in tests).
final dbProvider = Provider<AppDb>((ref) => throw UnimplementedError('dbProvider must be overridden'));

final tasksRepoProvider = Provider((ref) => TasksRepo(ref.watch(dbProvider)));
final sessionsRepoProvider = Provider((ref) => SessionsRepo(ref.watch(dbProvider)));
final schedulesRepoProvider = Provider((ref) => SchedulesRepo(ref.watch(dbProvider)));
final blockListsRepoProvider = Provider((ref) => BlockListsRepo(ref.watch(dbProvider)));
final settingsRepoProvider = Provider((ref) => SettingsRepo(ref.watch(dbProvider)));
final meetingsRepoProvider = Provider((ref) => MeetingsRepo(ref.watch(dbProvider)));
final meetingsProvider = StreamProvider<List<MeetingRow>>((ref) => ref.watch(meetingsRepoProvider).watchAll());
final meetingProvider = StreamProvider.family<MeetingRow?, String>((ref, id) => ref.watch(meetingsRepoProvider).watchOne(id));

/// Settings loaded at startup (initial value) and kept live.
final initialSettingsProvider = Provider<AppSettings>((ref) => const AppSettings());
final settingsProvider = StreamProvider<AppSettings>((ref) => ref.watch(settingsRepoProvider).watch());

AppSettings settingsOf(Ref ref) => ref.watch(appSettingsProvider);

/// Live settings, falling back to the values loaded at startup until the stream emits.
final appSettingsProvider = Provider<AppSettings>((ref) {
  final AppSettings? live = ref.watch(settingsProvider).value;
  return live ?? ref.watch(initialSettingsProvider);
});

/// Wall clock that ticks every second (UI only; logic uses timestamps).
final clockProvider = StreamProvider<DateTime>((ref) {
  final c = StreamController<DateTime>();
  c.add(DateTime.now());
  final t = Timer.periodic(const Duration(seconds: 1), (_) => c.add(DateTime.now()));
  ref.onDispose(() {
    t.cancel();
    c.close();
  });
  return c.stream;
});

/// Clock that ticks every minute (headers, phases).
final minuteProvider = StreamProvider<DateTime>((ref) {
  final c = StreamController<DateTime>();
  c.add(DateTime.now());
  final t = Timer.periodic(const Duration(seconds: 30), (_) => c.add(DateTime.now()));
  ref.onDispose(() {
    t.cancel();
    c.close();
  });
  return c.stream;
});

DateTime nowOf(Ref ref) => ref.watch(minuteProvider).value ?? DateTime.now();

final todayTasksProvider = StreamProvider<List<TaskRow>>((ref) {
  final now = nowOf(ref);
  return ref.watch(tasksRepoProvider).watchDay(now);
});

final allTasksProvider = StreamProvider<List<TaskRow>>((ref) => ref.watch(tasksRepoProvider).watchAll());

final taskProvider = StreamProvider.family<TaskWithSteps?, String>((ref, id) => ref.watch(tasksRepoProvider).watchOne(id));

final schedulesProvider = StreamProvider<List<ScheduleRow>>((ref) => ref.watch(schedulesRepoProvider).watchAll());

final blockListsProvider = StreamProvider<List<BlockListWithTargets>>((ref) => ref.watch(blockListsRepoProvider).watchAll());

final pointsProvider = StreamProvider<int>((ref) => ref.watch(sessionsRepoProvider).watchPoints());

final setupDoneProvider = StreamProvider<Set<String>>((ref) => ref.watch(sessionsRepoProvider).watchSetupDone());

final allRunsProvider = StreamProvider<List<SessionRunRow>>((ref) => ref.watch(sessionsRepoProvider).watchAll());

class FluxInfo {
  const FluxInfo(this.totalMin, this.hasCompleted);
  final int totalMin;
  final bool hasCompleted;
  FluxStage get stage => FluxRules.stageFor(totalFocusMin: totalMin, hasCompletedSession: hasCompleted);
  double get progress => FluxRules.progressInStage(totalFocusMin: totalMin, hasCompletedSession: hasCompleted);
  int? get minutesToNext => FluxRules.minutesToNext(totalFocusMin: totalMin, hasCompletedSession: hasCompleted);
  FluxStage? get next => stage == FluxStage.bloom ? null : FluxStage.values[stage.index + 1];
}

final fluxProvider = Provider<FluxInfo>((ref) {
  final runs = ref.watch(allRunsProvider).value ?? const [];
  final t = SessionsRepo.totalsOf(runs);
  return FluxInfo(t.totalMin, t.hasCompleted);
});

final emergencyUsesProvider = StreamProvider<List<EmergencyUseRow>>((ref) => ref.watch(sessionsRepoProvider).watchEmergencyUses());

/// True when planning screens (Today) use the night sky: after the evening start time.
final planningNightProvider = Provider<bool>((ref) {
  final now = ref.watch(minuteProvider).value ?? DateTime.now();
  final settings = ref.watch(appSettingsProvider);
  return planningPhaseAt(now, eveningStartMinute: settings.eveningStartMinute) == SkyPhase.night;
});
