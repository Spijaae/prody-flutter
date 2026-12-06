import 'dart:convert';

import 'points.dart';

/// Phases of a focus session (docs/architecture.md).
enum SessionPhase { running, paused, onBreak, timeUp, overtime, ended }

enum EndReason { completed, stoppedEarly, emergencyEnd, capReached }

/// Immutable snapshot of a running session. All time is derived from timestamps,
/// so a crash or OS kill can resume from the stored JSON.
class SessionState {
  const SessionState({
    required this.runId,
    required this.title,
    required this.plannedSec,
    required this.startedAt,
    required this.phase,
    this.taskId,
    this.scheduleId,
    this.blockListName,
    this.note,
    this.focusAccumSec = 0,
    this.overtimeAccumSec = 0,
    this.breakAccumSec = 0,
    this.segmentStartedAt,
    this.breakStartedAt,
    this.breakLenSec = 0,
    this.pausedAt,
    this.emergencyUntil,
    this.overtimeTargetSec = 0,
    this.endedAt,
    this.endReason,
    this.pauseCount = 0,
  });

  final String runId;
  final String title;
  final String? taskId;
  final String? scheduleId;
  final String? blockListName;
  final String? note;
  final int plannedSec;
  final DateTime startedAt;
  final SessionPhase phase;

  /// Seconds of focus in finished running segments (never more than [plannedSec]).
  final int focusAccumSec;
  final int overtimeAccumSec;
  final int breakAccumSec;

  /// Start of the current running/overtime segment.
  final DateTime? segmentStartedAt;
  final DateTime? breakStartedAt;
  final int breakLenSec;
  final DateTime? pausedAt;

  /// While set and in the future, blocking is paused (emergency unblock).
  final DateTime? emergencyUntil;

  /// Overtime the user agreed to so far ("Keep going · +15 min"), capped at 60 min.
  final int overtimeTargetSec;
  final DateTime? endedAt;
  final EndReason? endReason;

  /// Pauses taken so far in this session; each one makes the next harder (PauseRules).
  final int pauseCount;

  static const keepGoingStepSec = 15 * 60;
  static const overtimeCapSec = PointsRules.overtimeCapMin * 60;

  int _seg(DateTime now) => segmentStartedAt == null ? 0 : now.difference(segmentStartedAt!).inSeconds.clamp(0, 1 << 31);

  int focusedSec(DateTime now) {
    if (phase == SessionPhase.running) return (focusAccumSec + _seg(now)).clamp(0, plannedSec);
    return focusAccumSec;
  }

  int overtimeSec(DateTime now) {
    if (phase == SessionPhase.overtime) return (overtimeAccumSec + _seg(now)).clamp(0, overtimeCapSec);
    return overtimeAccumSec;
  }

  int breakSec(DateTime now) =>
      breakAccumSec + (phase == SessionPhase.onBreak && breakStartedAt != null ? now.difference(breakStartedAt!).inSeconds : 0);

  int remainingSec(DateTime now) => switch (phase) {
        SessionPhase.overtime => (overtimeTargetSec - overtimeSec(now)).clamp(0, overtimeCapSec),
        _ => (plannedSec - focusedSec(now)).clamp(0, plannedSec),
      };

  int breakRemainingSec(DateTime now) =>
      phase == SessionPhase.onBreak && breakStartedAt != null ? (breakLenSec - now.difference(breakStartedAt!).inSeconds).clamp(0, breakLenSec) : 0;

  double progress(DateTime now) => plannedSec == 0 ? 0 : focusedSec(now) / plannedSec;

  bool isBlocking(DateTime now) => phase != SessionPhase.ended && !(emergencyUntil != null && now.isBefore(emergencyUntil!));

  /// Planned end time if nothing else is paused or added.
  DateTime endsAt(DateTime now) => now.add(Duration(seconds: remainingSec(now)));

  int points(DateTime now) => PointsRules.forSession(focusedMin: focusedSec(now) ~/ 60, overtimeMin: overtimeSec(now) ~/ 60);

  bool get canKeepGoing => overtimeTargetSec < overtimeCapSec;

  SessionState copyWith({
    SessionPhase? phase,
    int? focusAccumSec,
    int? overtimeAccumSec,
    int? breakAccumSec,
    DateTime? segmentStartedAt,
    bool clearSegment = false,
    DateTime? breakStartedAt,
    bool clearBreak = false,
    int? breakLenSec,
    DateTime? pausedAt,
    bool clearPaused = false,
    DateTime? emergencyUntil,
    bool clearEmergency = false,
    int? overtimeTargetSec,
    DateTime? endedAt,
    EndReason? endReason,
    int? plannedSec,
    int? pauseCount,
  }) =>
      SessionState(
        runId: runId,
        title: title,
        taskId: taskId,
        scheduleId: scheduleId,
        blockListName: blockListName,
        note: note,
        plannedSec: plannedSec ?? this.plannedSec,
        startedAt: startedAt,
        phase: phase ?? this.phase,
        focusAccumSec: focusAccumSec ?? this.focusAccumSec,
        overtimeAccumSec: overtimeAccumSec ?? this.overtimeAccumSec,
        breakAccumSec: breakAccumSec ?? this.breakAccumSec,
        segmentStartedAt: clearSegment ? null : (segmentStartedAt ?? this.segmentStartedAt),
        breakStartedAt: clearBreak ? null : (breakStartedAt ?? this.breakStartedAt),
        breakLenSec: breakLenSec ?? this.breakLenSec,
        pausedAt: clearPaused ? null : (pausedAt ?? this.pausedAt),
        emergencyUntil: clearEmergency ? null : (emergencyUntil ?? this.emergencyUntil),
        overtimeTargetSec: overtimeTargetSec ?? this.overtimeTargetSec,
        endedAt: endedAt ?? this.endedAt,
        endReason: endReason ?? this.endReason,
        pauseCount: pauseCount ?? this.pauseCount,
      );

  Map<String, Object?> toJson() => {
        'runId': runId,
        'title': title,
        'taskId': taskId,
        'scheduleId': scheduleId,
        'blockListName': blockListName,
        'note': note,
        'plannedSec': plannedSec,
        'startedAt': startedAt.toIso8601String(),
        'phase': phase.name,
        'focusAccumSec': focusAccumSec,
        'overtimeAccumSec': overtimeAccumSec,
        'breakAccumSec': breakAccumSec,
        'segmentStartedAt': segmentStartedAt?.toIso8601String(),
        'breakStartedAt': breakStartedAt?.toIso8601String(),
        'breakLenSec': breakLenSec,
        'pausedAt': pausedAt?.toIso8601String(),
        'emergencyUntil': emergencyUntil?.toIso8601String(),
        'overtimeTargetSec': overtimeTargetSec,
        'pauseCount': pauseCount,
      };

  String encode() => jsonEncode(toJson());

  static SessionState decode(String s) {
    final m = jsonDecode(s) as Map<String, Object?>;
    DateTime? d(String k) => m[k] == null ? null : DateTime.parse(m[k]! as String);
    return SessionState(
      runId: m['runId']! as String,
      title: m['title']! as String,
      taskId: m['taskId'] as String?,
      scheduleId: m['scheduleId'] as String?,
      blockListName: m['blockListName'] as String?,
      note: m['note'] as String?,
      plannedSec: m['plannedSec']! as int,
      startedAt: d('startedAt')!,
      phase: SessionPhase.values.byName(m['phase']! as String),
      focusAccumSec: m['focusAccumSec']! as int,
      overtimeAccumSec: m['overtimeAccumSec']! as int,
      breakAccumSec: m['breakAccumSec']! as int,
      segmentStartedAt: d('segmentStartedAt'),
      breakStartedAt: d('breakStartedAt'),
      breakLenSec: m['breakLenSec']! as int,
      pausedAt: d('pausedAt'),
      emergencyUntil: d('emergencyUntil'),
      overtimeTargetSec: m['overtimeTargetSec']! as int,
      pauseCount: (m['pauseCount'] as int?) ?? 0,
    );
  }
}

/// Pure transitions. Every method takes `now` so tests can drive time.
abstract final class SessionMachine {
  static SessionState start({
    required String runId,
    required String title,
    required int plannedMin,
    required DateTime now,
    String? taskId,
    String? scheduleId,
    String? blockListName,
    String? note,
  }) =>
      SessionState(
        runId: runId,
        title: title,
        taskId: taskId,
        scheduleId: scheduleId,
        blockListName: blockListName,
        note: note,
        plannedSec: plannedMin * 60,
        startedAt: now,
        phase: SessionPhase.running,
        segmentStartedAt: now,
      );

  /// Moves time-based transitions forward: plan reached, break over, overtime step/cap reached.
  static SessionState tick(SessionState s, DateTime now) {
    switch (s.phase) {
      case SessionPhase.running:
        if (s.focusedSec(now) >= s.plannedSec) {
          return s.copyWith(phase: SessionPhase.timeUp, focusAccumSec: s.plannedSec, clearSegment: true);
        }
      case SessionPhase.onBreak:
        if (s.breakRemainingSec(now) <= 0) return endBreak(s, now);
      case SessionPhase.overtime:
        final ot = s.overtimeSec(now);
        if (ot >= SessionState.overtimeCapSec) {
          return end(s.copyWith(overtimeAccumSec: SessionState.overtimeCapSec, clearSegment: true, phase: SessionPhase.timeUp), now, EndReason.capReached);
        }
        if (ot >= s.overtimeTargetSec) {
          return s.copyWith(phase: SessionPhase.timeUp, overtimeAccumSec: ot, clearSegment: true);
        }
      case SessionPhase.paused:
      case SessionPhase.timeUp:
      case SessionPhase.ended:
        break;
    }
    if (s.emergencyUntil != null && !now.isBefore(s.emergencyUntil!)) {
      return s.copyWith(clearEmergency: true);
    }
    return s;
  }

  static SessionState _closeSegment(SessionState s, DateTime now) => switch (s.phase) {
        SessionPhase.running => s.copyWith(focusAccumSec: s.focusedSec(now), clearSegment: true),
        SessionPhase.overtime => s.copyWith(overtimeAccumSec: s.overtimeSec(now), clearSegment: true),
        _ => s,
      };

  static SessionState pause(SessionState s, DateTime now) {
    if (s.phase != SessionPhase.running) return s;
    return _closeSegment(s, now).copyWith(phase: SessionPhase.paused, pausedAt: now, pauseCount: s.pauseCount + 1);
  }

  static SessionState resume(SessionState s, DateTime now) {
    if (s.phase != SessionPhase.paused) return s;
    return s.copyWith(phase: SessionPhase.running, segmentStartedAt: now, clearPaused: true);
  }

  static SessionState startBreak(SessionState s, DateTime now, {required int minutes}) {
    if (s.phase != SessionPhase.running && s.phase != SessionPhase.paused) return s;
    final closed = _closeSegment(s, now);
    return closed.copyWith(
      phase: SessionPhase.onBreak,
      breakStartedAt: now,
      breakLenSec: minutes * 60,
      clearPaused: true,
    );
  }

  static SessionState endBreak(SessionState s, DateTime now) {
    if (s.phase != SessionPhase.onBreak) return s;
    final used = s.breakStartedAt == null ? 0 : now.difference(s.breakStartedAt!).inSeconds.clamp(0, s.breakLenSec);
    return s.copyWith(
      phase: SessionPhase.running,
      breakAccumSec: s.breakAccumSec + used,
      clearBreak: true,
      breakLenSec: 0,
      segmentStartedAt: now,
    );
  }

  /// "Keep going · +15 min" from the time's-up sheet. Overtime is capped at 60 min total.
  static SessionState keepGoing(SessionState s, DateTime now) {
    if (s.phase != SessionPhase.timeUp || !s.canKeepGoing) return s;
    final target = (s.overtimeTargetSec + SessionState.keepGoingStepSec).clamp(0, SessionState.overtimeCapSec);
    return s.copyWith(phase: SessionPhase.overtime, overtimeTargetSec: target, segmentStartedAt: now);
  }

  /// Emergency unblock for 30 minutes: the timer keeps running.
  static SessionState emergencyUnblock(SessionState s, DateTime now, Duration d) => s.copyWith(emergencyUntil: now.add(d));

  static SessionState end(SessionState s, DateTime now, EndReason reason) {
    if (s.phase == SessionPhase.ended) return s;
    final closed = s.phase == SessionPhase.onBreak ? endBreak(s, now) : s;
    final c2 = _closeSegment(closed, now);
    return c2.copyWith(phase: SessionPhase.ended, endedAt: now, endReason: reason, clearSegment: true, clearEmergency: true);
  }
}
