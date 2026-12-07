import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/rules/emergency.dart';
import '../../core/rules/points.dart';
import '../../core/rules/session_machine.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../data/repos.dart';
import '../../platform/app_blocker.dart';
import '../../platform/notifications.dart';
import 'ongoing_text.dart';

final appBlockerProvider = Provider<AppBlocker>((ref) => AppBlocker.create());

final sessionProvider = NotifierProvider<SessionController, SessionState?>(SessionController.new);

/// The heart of focus: owns the active session, persists it every 15 s and on every
/// transition, drives blocking and notifications. Time always comes from timestamps.
/// A paused session unblocks for at most this long. The pause itself has no limit, but if
/// Prody is killed while paused, blocking comes back on its own after this.
const _pauseUnblockCap = Duration(hours: 3);

class SessionController extends Notifier<SessionState?> {
  Timer? _ticker;
  StreamSubscription<BlockEvent>? _blockSub;
  StreamSubscription<void>? _islandSub;
  DateTime _lastPersist = DateTime.fromMillisecondsSinceEpoch(0);

  static const _timeUpNotifId = 1000;
  static const _breakOverNotifId = 1001;

  /// Injectable clock for tests.
  DateTime Function() clock = DateTime.now;

  SessionsRepo get _sessions => ref.read(sessionsRepoProvider);
  AppBlocker get _blocker => ref.read(appBlockerProvider);

  @override
  SessionState? build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _blockSub?.cancel();
      _islandSub?.cancel();
    });
    _islandSub = ref.read(appBlockerProvider).islandActionPokes().listen((_) => unawaited(applyIslandActions()));
    return null;
  }

  /// Resumes a session that was running when the app was killed.
  Future<void> restore() async {
    final row = await _sessions.active();
    if (row == null || row.stateJson == null) return;
    try {
      final s = SessionState.decode(row.stateJson!);
      state = SessionMachine.tick(s, clock());
      if (state!.phase == SessionPhase.ended) {
        await _finalize(state!);
        state = null;
        return;
      }
      await _startBlocker(state!);
      _startTicker();
      await applyIslandActions();
    } catch (e) {
      debugPrint('Could not restore session: $e');
    }
  }

  /// Applies Pause / Break / Resume taps from the island, each at the moment it was tapped,
  /// then re-syncs blocking and the island with the real session state. The native side
  /// already changed blocking on tap, so this only makes the session agree.
  Future<void> applyIslandActions() async {
    final taps = await _blocker.takeIslandActions();
    if (taps.isEmpty) return;
    var s = state;
    if (s == null) return;
    for (final (action, at) in taps) {
      final when = at.isAfter(clock()) ? clock() : at;
      s = SessionMachine.tick(s!, when);
      s = switch (action) {
        'pause' => SessionMachine.pause(s, when),
        'resume' => SessionMachine.resume(s, when),
        'break5' => SessionMachine.startBreak(s, when, minutes: 5),
        'endBreak' => SessionMachine.endBreak(s, when),
        _ => s,
      };
    }
    final next = SessionMachine.tick(s!, clock());
    await _apply(next);
    if (next.phase == SessionPhase.ended) return;
    await _syncBlocking(next);
    await _scheduleTimeUp(next);
    await _refreshOngoing();
  }

  bool get isActive => state != null && state!.phase != SessionPhase.ended;

  Future<void> start({required String title, required int minutes, String? taskId, String? scheduleId, String? blockListId}) async {
    if (isActive) return;
    final now = clock();
    final runId = newId();
    final lists = ref.read(blockListsRepoProvider);
    var list = blockListId != null ? await lists.getOne(blockListId) : await lists.getDefault();
    // No list yet (onboarding skipped): create it from the reasons picked in onboarding.
    list ??= await lists.getOne(await lists.ensureDefault(categories: ref.read(appSettingsProvider).reasons));
    String? note;
    if (scheduleId != null) note = (await ref.read(schedulesRepoProvider).getOne(scheduleId))?.note;
    final s = SessionMachine.start(
      runId: runId,
      title: title,
      plannedMin: minutes,
      now: now,
      taskId: taskId,
      scheduleId: scheduleId,
      blockListName: list?.list.name,
      note: note,
    );
    await _sessions.insert(SessionRunsCompanion.insert(
      id: runId,
      plannedMin: minutes,
      startedAt: now,
      title: Value(title),
      taskId: Value(taskId),
      scheduleId: Value(scheduleId),
      stateJson: Value(s.encode()),
    ));
    state = s;
    _startTicker();
    await _startBlocker(s, targets: list?.targets);
    try {
      await _scheduleTimeUp(s);
    } catch (e) {
      debugPrint('Time-up notification not scheduled: $e');
    }
  }

  Future<void> _startBlocker(SessionState s, {List<BlockTargetRow>? targets}) async {
    try {
      targets ??= (await ref.read(blockListsRepoProvider).getDefault())?.targets ?? const [];
      _blockedCount = targets.length;
      final now = clock();
      final plan = BlockPlan.fromTargets(targets, sessionName: s.title, endsAt: s.endsAt(now), note: s.note, startedAt: s.startedAt);
      // Sent even when permission is missing: Android keeps the plan and starts blocking
      // the moment the Accessibility service is switched on, mid-session included.
      if (await _blocker.status() != BlockerStatus.notSupported) {
        await _blocker.startBlocking(plan);
        await _syncBlocking(s);
      }
      await _pushOngoing(s);
      _blockSub ??= _blocker.events().listen((e) {
        final cur = state;
        unawaited(_sessions.logBlock(runId: cur?.runId, platform: defaultTargetPlatform.name, label: e.label, category: e.category));
      });
    } catch (e) {
      debugPrint('Blocker start failed: $e');
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  Future<void> _onTick() async {
    final s = state;
    if (s == null) return;
    final now = clock();
    final next = SessionMachine.tick(s, now);
    if (!identical(next, s)) {
      final wasTimeUp = s.phase != SessionPhase.timeUp && next.phase == SessionPhase.timeUp;
      final unblockEnded = s.emergencyUntil != null && next.emergencyUntil == null;
      await _apply(next);
      if (wasTimeUp) {
        unawaited(Notifications.instance.show(_timeUpNotifId, "Time's up!", '${s.title}: wrap up or keep going.', payload: 'session'));
      }
      final restChanged = isResting(s.phase) != isResting(next.phase);
      if ((unblockEnded || restChanged) && next.phase != SessionPhase.ended) unawaited(_syncBlocking(next));
      if (s.phase == SessionPhase.onBreak && next.phase == SessionPhase.running) {
        // A break that ran out by itself: time's up has to be scheduled again (the break cancelled it).
        unawaited(_scheduleTimeUp(next));
        unawaited(_refreshOngoing());
      }
    } else if (now.difference(_lastPersist) > const Duration(seconds: 15)) {
      await _persist(s);
    }
    if (now.second == 0 && s.phase == SessionPhase.running) unawaited(_refreshOngoing());
  }

  Future<void> _apply(SessionState next) async {
    state = next;
    if (next.phase == SessionPhase.ended) {
      await _finalize(next);
    } else {
      await _persist(next);
    }
  }

  Future<void> _persist(SessionState s) async {
    _lastPersist = clock();
    final now = clock();
    await _sessions.updateRun(
      s.runId,
      SessionRunsCompanion(
        focusedSec: Value(s.focusedSec(now)),
        overtimeSec: Value(s.overtimeSec(now)),
        breakSec: Value(s.breakSec(now)),
        stateJson: Value(s.encode()),
      ),
    );
  }

  Future<void> _refreshOngoing() async {
    final s = state;
    if (s == null) return;
    try {
      await _pushOngoing(s);
    } catch (_) {}
  }

  /// Number of apps/categories in the session's block list (for the island text).
  int _blockedCount = 0;

  Future<String?> _stepLine(SessionState s) async {
    if (s.taskId == null) return null;
    try {
      final t = await ref.read(tasksRepoProvider).getOne(s.taskId!);
      if (t == null || t.steps.isEmpty) return null;
      final cur = t.currentStep;
      if (cur == null) return 'All ${t.steps.length} steps done';
      return 'Step ${t.steps.indexOf(cur) + 1} of ${t.steps.length} · ${cur.title}';
    } catch (_) {
      return null;
    }
  }

  Future<void> _pushOngoing(SessionState s) async {
    final now = clock();
    final text = ongoingText(s, now, blockedCount: _blockedCount, stepLine: await _stepLine(s));
    final status = switch (s.phase) {
      SessionPhase.paused => 'paused',
      SessionPhase.onBreak => 'break',
      SessionPhase.overtime || SessionPhase.timeUp => 'overtime',
      _ => 'focus',
    };
    return _blocker.updateOngoing(
      title: s.title,
      endsAt: s.endsAt(now),
      status: status,
      countTo: s.phase == SessionPhase.onBreak ? now.add(Duration(seconds: s.breakRemainingSec(now))) : null,
      progress: (s.progress(now) * 100).round().clamp(0, 100),
      line: text.line,
      sub: text.sub,
    );
  }

  /// The OS fires these even when Prody is in the background or closed.
  Future<void> _scheduleTimeUp(SessionState s) async {
    await Notifications.instance.cancel(_timeUpNotifId);
    await Notifications.instance.cancel(_breakOverNotifId);
    final now = clock();
    if (s.phase == SessionPhase.running || s.phase == SessionPhase.overtime) {
      await Notifications.instance
          .schedule(_timeUpNotifId, s.endsAt(now), "Time's up!", '${s.title}: wrap up or keep going.', payload: 'session');
    } else if (s.phase == SessionPhase.onBreak) {
      await Notifications.instance.schedule(_breakOverNotifId, now.add(Duration(seconds: s.breakRemainingSec(now))), "Break's over",
          'Back to ${s.title}. Your blocked apps are blocked again.',
          payload: 'session');
    }
  }

  // ───── User actions ─────

  Future<void> pause() => _act((s, now) => SessionMachine.pause(s, now));
  Future<void> resume() => _act((s, now) => SessionMachine.resume(s, now));
  Future<void> startBreak(int minutes) => _act((s, now) => SessionMachine.startBreak(s, now, minutes: minutes));
  Future<void> endBreak() => _act((s, now) => SessionMachine.endBreak(s, now));
  Future<void> keepGoing() => _act((s, now) => SessionMachine.keepGoing(s, now));

  Future<void> _act(SessionState Function(SessionState, DateTime) f) async {
    final s = state;
    if (s == null) return;
    final next = f(s, clock());
    if (identical(next, s)) return;
    await _apply(next);
    if (isResting(s.phase) != isResting(next.phase) && next.phase != SessionPhase.ended) await _syncBlocking(next);
    await _scheduleTimeUp(next);
    await _refreshOngoing();
  }

  /// Pause and breaks are rest: apps unblock and come back when focus resumes (PRD 3.2).
  static bool isResting(SessionPhase p) => p == SessionPhase.paused || p == SessionPhase.onBreak;

  /// Makes the OS blocker match the session: off while resting or during an emergency unblock.
  Future<void> _syncBlocking(SessionState s) async {
    final now = clock();
    try {
      if (s.phase == SessionPhase.onBreak) {
        // Until the break ends, so blocking returns on its own even if Prody is closed.
        await _blocker.pauseBlocking(Duration(seconds: s.breakRemainingSec(now) + 2));
      } else if (s.phase == SessionPhase.paused) {
        await _blocker.pauseBlocking(_pauseUnblockCap);
      } else if (s.emergencyUntil != null && now.isBefore(s.emergencyUntil!)) {
        await _blocker.pauseBlocking(s.emergencyUntil!.difference(now));
      } else {
        await _blocker.resumeBlocking();
      }
    } catch (e) {
      debugPrint('Blocker sync failed: $e');
    }
  }

  /// D5: pause blocking for 30 min, keep the timer running. Returns false when no uses are left.
  Future<bool> emergencyUnblock() async {
    final s = state;
    if (s == null) return false;
    final now = clock();
    if (await _sessions.emergencyLeft(now) <= 0) return false;
    await _sessions.logEmergency(s.runId, 'unblock30');
    final next = SessionMachine.emergencyUnblock(s, now, EmergencyRules.unblockDuration);
    await _apply(next);
    await _syncBlocking(next);
    return true;
  }

  /// Ends the session now. Returns the run id for the summary screen.
  Future<String?> end(EndReason reason) async {
    final s = state;
    if (s == null) return null;
    if (reason == EndReason.emergencyEnd) await _sessions.logEmergency(s.runId, 'endSession');
    final ended = SessionMachine.end(s, clock(), reason);
    await _apply(ended);
    return ended.runId;
  }

  Future<void> _finalize(SessionState s) async {
    _ticker?.cancel();
    final now = s.endedAt ?? clock();
    final focusedSec = s.focusedSec(now);
    final overtimeSec = s.overtimeSec(now);
    final points = PointsRules.forSession(focusedMin: focusedSec ~/ 60, overtimeMin: overtimeSec ~/ 60);
    final base = PointsRules.forSession(focusedMin: focusedSec ~/ 60);
    var stepsDone = 0;
    if (s.taskId != null) {
      final t = await ref.read(tasksRepoProvider).getOne(s.taskId!);
      stepsDone = t?.steps.where((x) => x.doneAt != null && !x.doneAt!.isBefore(s.startedAt)).length ?? 0;
    }
    await _sessions.updateRun(
      s.runId,
      SessionRunsCompanion(
        endedAt: Value(now),
        focusedSec: Value(focusedSec),
        overtimeSec: Value(overtimeSec),
        breakSec: Value(s.breakSec(now)),
        endReason: Value((s.endReason ?? EndReason.completed).name),
        pointsEarned: Value(points),
        stepsDone: Value(stepsDone),
        stateJson: const Value(null),
      ),
    );
    await _sessions.addPoints(base, 'focus', refId: s.runId);
    await _sessions.addPoints(points - base, 'overtime', refId: s.runId);
    try {
      await _blocker.stopBlocking();
    } catch (_) {}
    await Notifications.instance.cancel(_timeUpNotifId);
    await Notifications.instance.cancel(_breakOverNotifId);
    state = null;
  }
}
