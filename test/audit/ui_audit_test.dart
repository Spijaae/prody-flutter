import 'dart:async';
// UI audit (not part of the normal suite): renders every screen with realistic data at
// several phone sizes, saves PNGs to build/audit/ and lists layout errors (overflows etc.).
// Run: PRODY_AUDIT=1 flutter test test/audit/ui_audit_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/app/app.dart';
import 'package:prody/app/router.dart';
import 'package:prody/core/rules/session_machine.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/providers.dart';
import 'package:prody/sync/sync_controller.dart';
import 'package:prody/data/settings_repo.dart';
import 'package:prody/features/session/session_controller.dart';

import '../flows/focus_flow_test.dart' show FakeBlocker;

const _key = Key('audit');

Future<void> _loadFonts() async {
  final fonts = {
    'Lato': ['Light', 'Regular', 'SemiBold', 'Bold', 'Black'].map((w) => 'assets/fonts/Lato-$w.ttf'),
    'DMSerifText': ['assets/fonts/DMSerifText-Regular.ttf'],
    'Geist': ['assets/fonts/geist/Geist-Bold.ttf'],
    'IconlyLight': ['assets/fonts/iconly/IconlyLight.ttf'],
    'IconlyBold': ['assets/fonts/iconly/IconlyBold.ttf'],
  };
  for (final e in fonts.entries) {
    final l = FontLoader(e.key);
    for (final f in e.value) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }
}

class _Config {
  const _Config(this.name, this.w, this.h, this.text);
  final String name;
  final double w, h, text;
}

const _configs = [
  _Config('390', 390, 844, 1.0),
  _Config('360', 360, 780, 1.0),
  _Config('360x1.3', 360, 780, 1.3),
];

Future<String> _seed(AppDb db, ProviderContainer c) async {
  final tasks = c.read(tasksRepoProvider);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final t1 = await tasks.add(
      title: 'Design System audit for the new onboarding flow',
      priority: 1,
      startAt: today.add(const Duration(hours: 15)),
      durationMin: 45);
  await tasks.addStep(t1, 'Audit colour tokens');
  await tasks.addStep(t1, 'Build the type scale');
  await tasks.add(title: 'Audit report', priority: 2, date: today, focusable: false);
  await tasks.add(title: "Reply to Rhea's review", priority: 3, date: today, durationMin: 10);
  final done = await tasks.add(title: 'Email sweep', priority: 4, startAt: today.add(const Duration(hours: 9)), durationMin: 25);
  await tasks.setDone(done, true);
  await tasks.add(title: 'Website testing', priority: 2, date: today.add(const Duration(days: 1)), durationMin: 45);
  await tasks.add(title: 'Clean up Figma pages', priority: 4);
  await c.read(meetingsRepoProvider).add(title: 'Onboarding review', at: now, transcript: '''
Rhea: Thanks for joining. Today we need to settle the onboarding redesign and the launch date.
Akash: The new onboarding flow tested well with five users last week. Most people finished setup in under two minutes.
Rhea: Great. The main problem was the blocking permission screen, people did not understand why we need accessibility.
Akash: I'll rewrite the permission screen copy by Friday.
Rhea: We decided to launch the onboarding redesign on the 15th.
Rhea: Can you send the test recordings to the design team?
Akash: Sure, I can do that tomorrow.
Rhea: We also need to update the screenshots in the store listing.
Rhea: The onboarding redesign test results will go into the launch review with the permission screen changes.
''');
  await c.read(schedulesRepoProvider).upsert(SchedulesCompanion.insert(
        id: 'sch1',
        name: 'Deep work',
        startMinuteOfDay: 9 * 60 + 30,
        durationMin: 90,
        weekdays: 31,
        createdAt: now,
      ));
  final sessions = c.read(sessionsRepoProvider);
  for (var d = 1; d <= 5; d++) {
    final start = now.subtract(Duration(days: d, hours: 2));
    await sessions.insert(SessionRunsCompanion.insert(
      id: 'run$d',
      plannedMin: 45,
      startedAt: start,
      title: const Value('Design System'),
      endedAt: Value(start.add(const Duration(minutes: 45))),
      focusedSec: Value(45 * 60 - d * 60),
      endReason: const Value('completed'),
      pointsEarned: const Value(45),
    ));
    await sessions.addPoints(45, 'focus', refId: 'run$d');
  }
  return t1;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  testWidgets('ui audit', (t) async {
    if (Platform.environment['PRODY_AUDIT'] != '1') return;
    await t.runAsync(_loadFonts);
    final report = StringBuffer();
    final errors = <String>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (d) {
      final msg = d.exceptionAsString().split('\n').first;
      final where = d.informationCollector?.call().map((e) => e.toString()).where((s) => s.contains('.dart:')).take(1).join() ?? '';
      errors.add('$msg ${where.trim()}');
    };
    Directory('build/audit').createSync(recursive: true);

    for (final cfg in _configs) {
      final db = AppDb(NativeDatabase.memory());
      // Seed before the app listens to the database (writes under live stream queries in the
      // test's fake-async zone can stall).
      final seedC = ProviderContainer(overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, name: 'Akash', reasons: ['social', 'video'])),
      ]);
      final (taskId, listId) = (await t.runAsync(() async {
        final id = await _seed(db, seedC);
        final list = await seedC.read(blockListsRepoProvider).ensureDefault(categories: ['social', 'video']);
        return (id, list);
      }))!;
      seedC.dispose();
      t.view.physicalSize = Size(cfg.w * 2, cfg.h * 2);
      t.view.devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = cfg.text;
      await t.pumpWidget(ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, name: 'Akash', reasons: ['social', 'video'])),
          appBlockerProvider.overrideWithValue(FakeBlocker()),
        ],
        child: const RepaintBoundary(key: _key, child: ProdyApp()),
      ));
      await _settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(ProdyApp)));

      Future<void> shot(String name, String route, {Future<void> Function()? before}) async {
        debugPrint('AUDIT ${cfg.name} $name');
        errors.clear();
        // Not awaited inside runAsync: the session's DB reads must interleave with the app's
        // live drift streams, which only progress as the test pumps.
        if (before != null) {
          unawaited(before());
          await _settle(t);
        }
        c.read(routerProvider).go(route);
        await _settle(t);
        // Let entrance animations (stagger, count-ups, bar growth) finish before the shot.
        for (var i = 0; i < 8; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
        final ro = t.renderObject<RenderRepaintBoundary>(find.byKey(_key));
        await t.runAsync(() async {
          final img = await ro.toImage(pixelRatio: 1);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          File('build/audit/${cfg.name}_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        final uniq = errors.toSet();
        report.writeln('[${cfg.name}] $name: ${uniq.isEmpty ? 'ok' : uniq.join(' | ')}');
      }

      for (final s in ['welcome', 'name', 'reasons', 'flux', 'blocking', 'notifications', 'first-focus']) {
        await shot('a_$s', s == 'welcome' ? '/welcome' : '/onboarding/$s');
      }
      await shot('b1_today', '/today');
      await shot('b2_tasks', '/tasks');
      await shot('b5_calendar', '/tasks?view=calendar');
      await shot('b4_detail', '/tasks/$taskId');
      await shot('c1_focus', '/focus');
      await shot('d1_schedule_new', '/schedules/new');
      await shot('d1_schedule_edit', '/schedules/sch1');
      await shot('d6_blocklist', '/blocklists/$listId');
      await shot('d4_shield', '/shield?app=Instagram&cat=social');
      await shot('e1_evening', '/evening');
      await shot('e2_insights', '/insights');
      await shot('e3_me', '/me');
      await shot('f1_sync', '/sync');
      await shot('f1b_sync_qr', '/sync', before: () => c.read(syncProvider.notifier).showCode());
      await shot('f2_meetings', '/meetings');
      final meetingId = (await t.runAsync(() => c.read(meetingsRepoProvider).watchAll().first))!.first.id;
      await shot('f3_meeting', '/meetings/$meetingId');
      await shot('c6_summary', '/session/summary/run1');
      await shot('c7_grew', '/session/grew');
      await shot('c3_running', '/session',
          before: () => c
              .read(sessionProvider.notifier)
              .start(title: 'Design System audit for the new onboarding flow', minutes: 45, taskId: taskId));
      // C3 pause check: hold the pause button for the full 3 s, pick a reason, shoot the sheet.
      final g = await t.startGesture(t.getCenter(find.byTooltip('Press and hold to pause')));
      for (var i = 0; i < 34; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await g.up();
      await _settle(t);
      await t.tap(find.text("I'm tired"));
      await shot('c3_pause_sheet', '/session');
      await t.tap(find.text('Keep focusing'));
      await _settle(t);
      await shot('b1_today_island', '/today');
      await shot('c1_focus_active', '/focus');
      await shot('c4_break', '/session', before: () => c.read(sessionProvider.notifier).startBreak(5));
      await shot('c3_paused', '/session', before: () async {
        await c.read(sessionProvider.notifier).endBreak();
        await c.read(sessionProvider.notifier).pause();
      });
      unawaited(c.read(sessionProvider.notifier).end(EndReason.completed));
      await _settle(t);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
      await t.runAsync(db.close);
      await t.pump(const Duration(seconds: 1));
    }
    FlutterError.onError = prevOnError;
    t.platformDispatcher.clearTextScaleFactorTestValue();
    File('build/audit/report.txt').writeAsStringSync(report.toString());
    // ignore: avoid_print
    print(report);
  });

  testWidgets('night today audit', (t) async {
    if (Platform.environment['PRODY_AUDIT'] != '1') return;
    await t.runAsync(_loadFonts);
    Directory('build/audit').createSync(recursive: true);
    final db = AppDb(NativeDatabase.memory());
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    await t.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, name: 'Akash', reasons: ['social'])),
        appBlockerProvider.overrideWithValue(FakeBlocker()),
        planningNightProvider.overrideWithValue(true),
      ],
      child: const RepaintBoundary(key: _key, child: ProdyApp()),
    ));
    await _settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(ProdyApp)));
    Future<void> shot(String name) async {
      final ro = t.renderObject<RenderRepaintBoundary>(find.byKey(_key));
      await t.runAsync(() async {
        final img = await ro.toImage(pixelRatio: 1);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/audit/night_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    c.read(routerProvider).go('/today');
    await _settle(t);
    unawaited(c.read(sessionProvider.notifier).start(title: 'First focus', minutes: 25));
    await _settle(t);
    await shot('today_empty_island');
    unawaited(c.read(sessionProvider.notifier).end(EndReason.completed));
    await _settle(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(db.close);
    await t.pump(const Duration(seconds: 1));
  });
}
