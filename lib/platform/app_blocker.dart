import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import 'categories.dart';
import 'windows_blocker_web.dart' if (dart.library.ffi) 'windows_blocker.dart';

/// [stopped]: switched on in Settings, but Android isn't running the blocker (after a crash, or
/// the phone's battery manager stopped it). Turning it off and on again fixes it.
enum BlockerStatus { notSupported, needsPermission, stopped, ready }

/// An app the user can pick for a block list.
class PickableApp {
  const PickableApp({required this.id, required this.label, this.category});
  final String id; // package name (Android) or exe name (Windows)
  final String label;
  final String? category;
}

/// What to block during a session.
class BlockPlan {
  const BlockPlan({
    required this.sessionName,
    required this.endsAt,
    required this.categories,
    required this.apps,
    this.note,
    this.startedAt,
  });

  final String sessionName;
  final String? note;
  final DateTime endsAt;
  final DateTime? startedAt;
  final List<String> categories;
  final List<String> apps;

  static BlockPlan fromTargets(List<BlockTargetRow> targets,
      {required String sessionName, required DateTime endsAt, String? note, DateTime? startedAt}) {
    final platform = kIsWeb ? 'other' : (Platform.isAndroid ? 'android' : (Platform.isWindows ? 'windows' : 'other'));
    return BlockPlan(
      sessionName: sessionName,
      note: note,
      endsAt: endsAt,
      startedAt: startedAt,
      categories: [
        for (final t in targets)
          if (t.kind == 'category') t.value
      ],
      apps: [
        for (final t in targets)
          if (t.kind == 'app' && (t.platform == platform || t.platform == 'any')) t.value
      ],
    );
  }

  /// Resolved app IDs for this platform (category lists + explicit apps).
  Set<String> resolvedApps({required bool android}) => {
        ...apps.map((a) => android ? a : a.toLowerCase()),
        for (final k in categories) ...?(android ? categoryByKey(k)?.androidPackages : categoryByKey(k)?.windowsExes),
      };

  List<int> get androidSystemCategories => {
        for (final k in categories) ...?categoryByKey(k)?.androidSystemCategories,
      }.toList();
}

/// "Blocked app X at t" — feeds D4 and Insights "most blocked".
class BlockEvent {
  const BlockEvent({required this.appId, required this.label, required this.category, required this.at});
  final String appId;
  final String label;
  final String category;
  final DateTime at;
}

/// One interface; each platform implements it natively (docs/blocking.md).
abstract class AppBlocker {
  Future<BlockerStatus> status();
  Future<bool> requestPermission();
  Future<List<PickableApp>> listApps();
  Future<void> startBlocking(BlockPlan plan);
  Future<void> pauseBlocking(Duration d);
  Future<void> resumeBlocking();
  Future<void> stopBlocking();
  Stream<BlockEvent> events();

  /// Ongoing "Focus · mm:ss left" indicator (Android foreground service).
  /// The ongoing "island" notification. [status] is focus, overtime, paused or break;
  /// [countTo] is what the countdown counts to (session end, or break end).
  Future<void> updateOngoing({
    required String title,
    required DateTime endsAt,
    required String status,
    DateTime? countTo,
    int progress = 0,
    String? line,
    String? sub,
  }) async {}

  /// Island (ongoing notification) button taps waiting to be applied: (action, tapped at).
  /// Actions: pause, resume, break5, endBreak.
  Future<List<(String, DateTime)>> takeIslandActions() async => const [];

  /// Fires when an island button was tapped while Prody is running.
  Stream<void> islandActionPokes() => const Stream.empty();

  static AppBlocker create() {
    if (kIsWeb) return NoopBlocker();
    if (Platform.isAndroid) return AndroidBlocker();
    if (Platform.isWindows) return WindowsBlocker();
    return NoopBlocker();
  }
}

class NoopBlocker extends AppBlocker {
  @override
  Future<BlockerStatus> status() async => BlockerStatus.notSupported;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<List<PickableApp>> listApps() async => const [];
  @override
  Future<void> startBlocking(BlockPlan plan) async {}
  @override
  Future<void> pauseBlocking(Duration d) async {}
  @override
  Future<void> resumeBlocking() async {}
  @override
  Future<void> stopBlocking() async {}
  @override
  Stream<BlockEvent> events() => const Stream.empty();
}

/// Android: AccessibilityService + shield activity + foreground service (Kotlin side).
class AndroidBlocker extends AppBlocker {
  static const _ch = MethodChannel('prody/blocker');
  static const _ev = EventChannel('prody/blocker/events');
  Stream<BlockEvent>? _events;

  @override
  Future<BlockerStatus> status() async {
    final s = await _ch.invokeMethod<String>('status');
    return switch (s) {
      'ready' => BlockerStatus.ready,
      'needsPermission' => BlockerStatus.needsPermission,
      'stopped' => BlockerStatus.stopped,
      _ => BlockerStatus.notSupported,
    };
  }

  @override
  Future<bool> requestPermission() async => await _ch.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<List<PickableApp>> listApps() async {
    final raw = await _ch.invokeListMethod<Map<Object?, Object?>>('listApps') ?? const [];
    return [
      for (final m in raw) PickableApp(id: m['package']! as String, label: m['label']! as String, category: m['category'] as String?),
    ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  }

  @override
  Future<void> startBlocking(BlockPlan plan) => _ch.invokeMethod('startBlocking', {
        'sessionName': plan.sessionName,
        'note': plan.note,
        'endsAt': plan.endsAt.millisecondsSinceEpoch,
        'startedAt': (plan.startedAt ?? DateTime.now()).millisecondsSinceEpoch,
        'packages': plan.resolvedApps(android: true).toList(),
        'systemCategories': plan.androidSystemCategories,
        'categoryTitles': {
          for (final c in blockCategories)
            for (final p in c.androidPackages) p: c.shieldTitle,
        },
      });

  @override
  Future<void> pauseBlocking(Duration d) => _ch.invokeMethod('pauseBlocking', {'untilMs': DateTime.now().add(d).millisecondsSinceEpoch});

  @override
  Future<void> resumeBlocking() => _ch.invokeMethod('resumeBlocking');

  @override
  Future<void> stopBlocking() => _ch.invokeMethod('stopBlocking');

  @override
  Future<void> updateOngoing({
    required String title,
    required DateTime endsAt,
    required String status,
    DateTime? countTo,
    int progress = 0,
    String? line,
    String? sub,
  }) =>
      _ch.invokeMethod('updateOngoing', {
        'line': line,
        'sub': sub,
        'title': title,
        'endsAt': endsAt.millisecondsSinceEpoch,
        'countTo': (countTo ?? endsAt).millisecondsSinceEpoch,
        'status': status,
        'progress': progress,
      });

  static final _islandPokes = StreamController<void>.broadcast();

  @override
  Stream<void> islandActionPokes() => _islandPokes.stream;

  @override
  Future<List<(String, DateTime)>> takeIslandActions() async {
    try {
      final list = await _ch.invokeMethod<List<Object?>>('takeIslandActions') ?? const [];
      return [
        for (final e in list.cast<Map<Object?, Object?>>())
          (e['action']! as String, DateTime.fromMillisecondsSinceEpoch((e['at']! as num).toInt())),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Stream<BlockEvent> events() => _events ??= _ev.receiveBroadcastStream().map((e) {
        final m = e as Map<Object?, Object?>;
        final pkg = m['package']! as String;
        final cat = categoryForApp(androidPackage: pkg);
        return BlockEvent(
          appId: pkg,
          label: (m['label'] as String?) ?? pkg,
          category: cat?.label ?? 'Apps',
          at: DateTime.fromMillisecondsSinceEpoch(m['at']! as int),
        );
      }).asBroadcastStream();

  /// On-device crash log (files/crash.txt). Null when empty or not on Android.
  static Future<String?> crashLog() async {
    try {
      return await _ch.invokeMethod<String>('crashLog');
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearCrashLog() async {
    try {
      await _ch.invokeMethod('clearCrashLog');
    } catch (_) {}
  }

  /// Appends a Dart error to the crash log. Never throws.
  static Future<void> logError(Object error, StackTrace? stack) async {
    try {
      await _ch.invokeMethod('logError', {'text': '$error\n${stack ?? ''}'});
    } catch (_) {}
  }

  /// Routes sent by the native side: the shield's buttons and the ongoing notification.
  /// [onRoute] gets "/session" or "/session?exit=1". Also delivers a route that cold-started the app.
  static Future<void> listenForRoutes(void Function(String route) onRoute) async {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'openRoute' && call.arguments is String) onRoute(call.arguments as String);
      if (call.method == 'islandAction') _islandPokes.add(null);
    });
    try {
      final pending = await _ch.invokeMethod<String>('takePendingRoute');
      if (pending != null) onRoute(pending);
    } on MissingPluginException {
      // Not running on the Android embedding (tests).
    }
  }

  /// True when battery optimisation won't hold back Prody's alarms (always true off Android).
  static Future<bool> ignoringBatteryOptimizations() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      return await _ch.invokeMethod<bool>('ignoringBattery') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens an Android settings page: exactAlarm, battery, batteryAsk, notifications, appInfo.
  static Future<void> openSetting(String which) => _ch.invokeMethod('openSetting', {'which': which});
}
