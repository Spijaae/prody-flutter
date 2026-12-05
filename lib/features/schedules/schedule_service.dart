import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/rules/schedule_rules.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../platform/notifications.dart';
import '../session/session_controller.dart';

final scheduleServiceProvider = Provider<ScheduleService>((ref) {
  final s = ScheduleService(ref);
  ref.onDispose(s.dispose);
  return s;
});

/// Expands repeating schedules into the next 7 days of notifications and starts
/// a scheduled session on time while Prody is running (PRD §3.1).
class ScheduleService {
  ScheduleService(this.ref) {
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => autoStartDue(null));
  }

  final Ref ref;
  Timer? _timer;
  final _scheduledIds = <int>{};
  final _autoStarted = <String>{};

  void dispose() => _timer?.cancel();

  Future<void> sync() async {
    final schedules = await ref.read(schedulesRepoProvider).all();
    final settings = await ref.read(settingsRepoProvider).get();
    for (final id in _scheduledIds) {
      await Notifications.instance.cancel(id);
    }
    _scheduledIds.clear();
    final now = DateTime.now();
    final until = now.add(const Duration(days: 7));
    for (final s in schedules.where((s) => s.enabled)) {
      for (final start in ScheduleRules.occurrences(
        weekdaysMask: s.weekdays,
        startMinuteOfDay: s.startMinuteOfDay,
        fromLocal: now,
        toLocal: until,
        restDaysMask: settings.restDays,
      )) {
        final lead = s.reminderLeadMin;
        if (lead > 0) {
          final id = ScheduleRules.notifId(s.id, start, reminder: true);
          _scheduledIds.add(id);
          await Notifications.instance.schedule(
            id,
            start.subtract(Duration(minutes: lead)),
            '${s.name} starts in $lead min',
            'Apps on your block list will be blocked. Tap to start now.',
            payload: 'schedule:${s.id}',
          );
        }
        final id = ScheduleRules.notifId(s.id, start, reminder: false);
        _scheduledIds.add(id);
        await Notifications.instance.schedule(
          id,
          start,
          '${s.name} is starting',
          '${Fmt.duration(s.durationMin)} focus · ${Fmt.hm(start)}–${Fmt.hm(start.add(Duration(minutes: s.durationMin)))}',
          payload: 'schedule:${s.id}',
        );
      }
    }
  }

  /// Starts any scheduled session whose start time has come (and whose window hasn't ended).
  Future<void> autoStartDue(BuildContext? context) async {
    final session = ref.read(sessionProvider.notifier);
    if (session.isActive) return;
    final settings = await ref.read(settingsRepoProvider).get();
    final now = DateTime.now();
    if (settings.isRestDay(now)) return;
    final schedules = await ref.read(schedulesRepoProvider).all();
    final runs = await ref.read(sessionsRepoProvider).all();
    for (final s in schedules.where((s) => s.enabled)) {
      final starts = ScheduleRules.occurrences(
        weekdaysMask: s.weekdays,
        startMinuteOfDay: s.startMinuteOfDay,
        fromLocal: DateTime(now.year, now.month, now.day),
        toLocal: now.add(const Duration(seconds: 1)),
        restDaysMask: settings.restDays,
      );
      for (final start in starts) {
        final end = start.add(Duration(minutes: s.durationMin));
        final key = '${s.id}@${start.toIso8601String()}';
        if (_autoStarted.contains(key) || !now.isBefore(end)) continue;
        if (now.difference(start) > const Duration(minutes: 10)) continue; // too late: it's "missed"
        final already = runs.any((r) => r.scheduleId == s.id && !r.startedAt.isBefore(start.subtract(const Duration(minutes: 30))));
        if (already) continue;
        _autoStarted.add(key);
        await _start(s, end.difference(now).inMinutes.clamp(5, s.durationMin));
        return;
      }
    }
  }

  Future<void> startFromNotification(String scheduleId) async {
    final s = await ref.read(schedulesRepoProvider).getOne(scheduleId);
    if (s == null) return;
    if (ref.read(sessionProvider.notifier).isActive) {
      ref.read(routerProvider).go('/session');
      return;
    }
    await _start(s, s.durationMin);
  }

  Future<void> _start(ScheduleRow s, int minutes) async {
    await ref.read(sessionProvider.notifier).start(
          title: s.name,
          minutes: minutes,
          scheduleId: s.id,
          blockListId: s.blockListId,
        );
    ref.read(routerProvider).go('/session');
  }
}
