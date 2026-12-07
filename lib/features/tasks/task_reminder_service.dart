import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/rules/task_reminders.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../platform/notifications.dart';

/// Keeps one OS-scheduled reminder per timed, open task for the next 7 days (PRD 2.2).
/// Re-plans whenever tasks change (here or through Wi-Fi sync), the lead time changes, or the app resumes.
final taskReminderServiceProvider = Provider<TaskReminderService>((ref) {
  final s = TaskReminderService(ref);
  ref.onDispose(s.dispose);
  return s;
});

class TaskReminderService {
  TaskReminderService(this.ref) {
    _sub = ref.read(tasksRepoProvider).watchAll().listen((t) {
      _tasks = t;
      _queue();
    });
    ref.listen(appSettingsProvider.select((s) => s.reminderLeadMin), (_, __) => _queue());
  }

  final Ref ref;
  StreamSubscription<List<TaskRow>>? _sub;
  List<TaskRow>? _tasks;
  Timer? _debounce;
  final _scheduled = <int>{};
  Future<void>? _running;

  void dispose() {
    _sub?.cancel();
    _debounce?.cancel();
  }

  void _queue() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => unawaited(sync()));
  }

  /// Cancels reminders no longer wanted and schedules the rest. Safe to call any time.
  Future<void> sync() async {
    // One pass at a time; a call during a pass waits for it and runs again.
    while (_running != null) {
      await _running;
    }
    final run = _sync();
    _running = run;
    try {
      await run;
    } finally {
      _running = null;
    }
  }

  Future<void> _sync() async {
    final tasks = _tasks ?? await ref.read(tasksRepoProvider).watchAll().first;
    final plan = TaskReminderRules.plan(
      tasks: [
        for (final t in tasks)
          ReminderTask(
            id: t.id,
            title: t.title,
            startAt: t.startAt,
            durationMin: t.durationMin,
            done: t.doneAt != null,
            focusable: t.focusable,
          ),
      ],
      now: DateTime.now(),
      leadMin: ref.read(appSettingsProvider).reminderLeadMin,
      hm: Fmt.hm,
    );
    final want = {for (final r in plan) r.id};
    // Pending ids survive restarts, so stale reminders from a past run are found too.
    final stale = {..._scheduled, ...(await Notifications.instance.pendingIds()).where(TaskReminderRules.isTaskReminderId)}
      ..removeAll(want);
    for (final id in stale) {
      await Notifications.instance.cancel(id);
    }
    _scheduled.clear();
    for (final r in plan) {
      await Notifications.instance.schedule(r.id, r.at, r.title, r.body, payload: r.payload, reminder: true);
      _scheduled.add(r.id);
    }
    debugPrint('Task reminders: ${plan.length} scheduled, ${stale.length} cancelled');
  }
}
