import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../features/me/me_screen.dart' show notificationHealthProvider;
import '../features/schedules/schedule_service.dart';
import '../features/session/session_controller.dart';
import '../features/tasks/task_reminder_service.dart';
import '../platform/app_blocker.dart';
import '../platform/notifications.dart';
import '../sync/sync_controller.dart';
import 'router.dart';

class ProdyApp extends ConsumerStatefulWidget {
  const ProdyApp({super.key});

  @override
  ConsumerState<ProdyApp> createState() => _ProdyAppState();
}

class _ProdyAppState extends ConsumerState<ProdyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Notifications.instance.tapped.addListener(_onNotificationTap);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(sessionProvider.notifier).restore();
      if (!mounted) return;
      if (ref.read(sessionProvider) != null) ref.read(routerProvider).go('/session');
      unawaited(ref.read(scheduleServiceProvider).sync());
      ref.read(taskReminderServiceProvider); // keeps task reminders in step with the task list
      ref.read(syncProvider); // starts Wi-Fi sync if a device is paired
      // A browser opened from a pairing QR shows Sync, where pairing happens on its own.
      if (kIsWeb && Uri.base.queryParameters.containsKey('pair')) ref.read(routerProvider).go('/sync');
      _onNotificationTap();
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        unawaited(AndroidBlocker.listenForRoutes(_openNativeRoute));
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Notifications.instance.tapped.removeListener(_onNotificationTap);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(sessionProvider.notifier).applyIslandActions());
      unawaited(ref.read(scheduleServiceProvider).sync());
      unawaited(ref.read(taskReminderServiceProvider).sync());
      ref.invalidate(notificationHealthProvider); // back from system settings
      unawaited(ref.read(scheduleServiceProvider).autoStartDue(context));
      unawaited(ref.read(syncProvider.notifier).syncAll(quiet: true));
    }
  }

  /// From the native shield / ongoing notification. Only session routes are accepted.
  void _openNativeRoute(String route) {
    if (!mounted || !route.startsWith('/session')) return;
    ref.read(routerProvider).go(ref.read(sessionProvider) != null ? route : '/today');
  }

  void _onNotificationTap() {
    final p = Notifications.instance.tapped.value;
    if (p == null) return;
    Notifications.instance.tapped.value = null;
    final router = ref.read(routerProvider);
    if (p == 'session' && ref.read(sessionProvider) != null) {
      router.go('/session');
    } else if (p.startsWith('task:')) {
      router.push('/tasks/${p.substring(5)}');
    } else if (p.startsWith('schedule:')) {
      unawaited(ref.read(scheduleServiceProvider).startFromNotification(p.substring(9)));
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'Prody',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        routerConfig: ref.watch(routerProvider),
      );
}
