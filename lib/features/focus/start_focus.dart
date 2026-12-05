import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/db.dart';
import '../../data/providers.dart';
import '../session/session_controller.dart';

/// Starts a focus session and opens the running screen. If one is already running, opens it.
Future<void> startFocus(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required int minutes,
  String? taskId,
  String? scheduleId,
  String? blockListId,
}) async {
  final c = ref.read(sessionProvider.notifier);
  try {
    if (!c.isActive) {
      await c.start(title: title, minutes: minutes, taskId: taskId, scheduleId: scheduleId, blockListId: blockListId);
    }
  } catch (e, st) {
    debugPrint('Could not start focus: $e\n$st');
    if (!c.isActive) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't start focus: $e")));
      }
      return;
    }
  }
  if (context.mounted) context.go('/session');
}

Future<void> startTaskFocus(BuildContext context, WidgetRef ref, TaskRow t) {
  final settings = ref.read(appSettingsProvider);
  return startFocus(context, ref, title: t.title, minutes: t.durationMin ?? settings.defaultFocusMin, taskId: t.id);
}
