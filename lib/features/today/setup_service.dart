import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../platform/app_blocker.dart';
import '../../platform/notifications.dart';
import '../session/session_controller.dart';

/// B6 setup checklist (PRD §4): +50 points once each.
enum SetupItem {
  tasks('tasks', 'Add your first 3 tasks'),
  blocking('blocking', 'Allow blocking'),
  notifications('notifications', 'Allow notifications'),
  blocklist('blocklist', 'Set a block list'),
  schedule('schedule', 'Schedule a session');

  const SetupItem(this.key, this.label);
  final String key;
  final String label;
}

final setupCheckerProvider = Provider((ref) => SetupChecker(ref));

class SetupChecker {
  SetupChecker(this.ref);
  final Ref ref;

  /// Awards any item whose condition is now true. Returns the set of done keys.
  Future<Set<String>> check() async {
    final sessions = ref.read(sessionsRepoProvider);
    final done = <String>{};
    if (await ref.read(tasksRepoProvider).count() >= 3) done.add(SetupItem.tasks.key);
    try {
      if (await ref.read(appBlockerProvider).status() == BlockerStatus.ready) done.add(SetupItem.blocking.key);
    } catch (_) {}
    if (await Notifications.instance.enabled()) done.add(SetupItem.notifications.key);
    final list = await ref.read(blockListsRepoProvider).getDefault();
    if (list != null && list.targets.isNotEmpty) done.add(SetupItem.blocklist.key);
    if ((await ref.read(schedulesRepoProvider).all()).isNotEmpty) done.add(SetupItem.schedule.key);
    for (final k in done) {
      await sessions.awardSetupItem(k);
    }
    return done;
  }
}
