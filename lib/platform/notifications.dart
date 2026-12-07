import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app_blocker.dart';

/// What stands between Prody and a notification arriving on time.
class NotificationHealth {
  const NotificationHealth({required this.allowed, this.exactAlarms = true, this.backgroundOk = true});

  /// The OS lets Prody post notifications at all.
  final bool allowed;

  /// Android: alarms may fire at the exact minute.
  final bool exactAlarms;

  /// Android: battery saving won't hold reminders back while Prody is closed.
  final bool backgroundOk;

  bool get allGood => allowed && exactAlarms && backgroundOk;
}

/// Local notifications: session reminders, task reminders, time's up, break over.
/// Scheduled times are absolute instants (UTC), so no local time-zone lookup is needed.
class Notifications {
  Notifications._();
  static final instance = Notifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Payload of the notification that launched or was tapped in the app (e.g. "schedule:<id>").
  final tapped = ValueNotifier<String?>(null);

  static const _channel = AndroidNotificationDetails(
    'prody_focus',
    'Focus sessions',
    channelDescription: 'Reminders before sessions and when time is up',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const _reminders = AndroidNotificationDetails(
    'prody_reminders',
    'Task reminders',
    channelDescription: 'A heads-up before a task with a start time',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
  );

  /// Failures go to the on-device crash log (Me → Copy crash log), so a silent miss can be traced.
  static void _log(String what, Object e, [StackTrace? st]) {
    debugPrint('$what: $e');
    if (!kIsWeb && Platform.isAndroid) unawaited(AndroidBlocker.logError('Notifications · $what: $e', st));
  }

  Future<void> init() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isWindows || Platform.isLinux || Platform.isMacOS || Platform.isIOS)) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          windows: WindowsInitializationSettings(
            appName: 'Prody',
            appUserModelId: 'com.prody.prody',
            guid: '5d0b6a3e-8a0e-4c39-9d5b-7a1d3c2f4e61',
          ),
          linux: LinuxInitializationSettings(defaultActionName: 'Open'),
        ),
        onDidReceiveNotificationResponse: (r) => tapped.value = r.payload,
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) tapped.value = launch!.notificationResponse?.payload;
      _ready = true;
    } catch (e, st) {
      _log('init failed', e, st);
    }
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    if (Platform.isAndroid) {
      final a = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final ok = await a?.requestNotificationsPermission() ?? false;
      await a?.requestExactAlarmsPermission();
      return ok;
    }
    return true;
  }

  Future<bool> enabled() async {
    if (!_ready) return false;
    if (Platform.isAndroid) {
      return await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.areNotificationsEnabled() ?? false;
    }
    return true;
  }

  Future<NotificationHealth> health() async {
    if (!_ready) return const NotificationHealth(allowed: false);
    if (!Platform.isAndroid) return const NotificationHealth(allowed: true);
    final a = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    bool exact = true;
    try {
      exact = await a?.canScheduleExactNotifications() ?? true;
    } catch (_) {}
    return NotificationHealth(
      allowed: await enabled(),
      exactAlarms: exact,
      backgroundOk: await AndroidBlocker.ignoringBatteryOptimizations(),
    );
  }

  /// The system page where Prody's notifications are switched on.
  Future<void> openSettings() async {
    if (!kIsWeb && Platform.isAndroid) await AndroidBlocker.openSetting('notifications');
  }

  /// One notification now and one scheduled [later], to prove both paths work.
  Future<void> sendTest({Duration later = const Duration(seconds: 30)}) async {
    await show(_testNowId, 'Notifications work', "You'll hear from Prody before tasks and when focus ends.");
    await schedule(_testLaterId, DateTime.now().add(later), 'Reminders work too',
        'This one was scheduled. Task and session reminders will arrive like this, even with Prody closed.',
        reminder: true);
  }

  static const _testNowId = 990;
  static const _testLaterId = 991;

  /// Ids of notifications waiting to fire.
  Future<Set<int>> pendingIds() async {
    if (!_ready) return const {};
    try {
      return {for (final r in await _plugin.pendingNotificationRequests()) r.id};
    } catch (e) {
      return const {};
    }
  }

  Future<void> show(int id, String title, String body, {String? payload}) async {
    if (!_ready) return;
    try {
      await _plugin.show(id: id, title: title, body: body, notificationDetails: const NotificationDetails(android: _channel), payload: payload);
    } catch (e, st) {
      _log('show failed', e, st);
    }
  }

  Future<void> schedule(int id, DateTime at, String title, String body, {String? payload, bool reminder = false}) async {
    if (!_ready || at.isBefore(DateTime.now())) return;
    final details = NotificationDetails(android: reminder ? _reminders : _channel);
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      // Exact alarms not permitted: fall back to inexact.
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      } catch (e2, st) {
        _log('schedule failed ($e)', e2, st);
      }
    }
  }

  Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Could not cancel notification: $e');
    }
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Could not cancel notifications: $e');
    }
  }
}
