import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/app/app.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/providers.dart';
import 'package:prody/data/settings_repo.dart';
import 'package:prody/core/rules/session_machine.dart';
import 'package:prody/features/session/session_controller.dart';
import 'package:prody/platform/app_blocker.dart';

class FakeBlocker extends AppBlocker {
  final calls = <String>[];
  BlockPlan? plan;
  @override
  Future<BlockerStatus> status() async => BlockerStatus.ready;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<List<PickableApp>> listApps() async => const [];
  @override
  Future<void> startBlocking(BlockPlan plan) async {
    this.plan = plan;
    calls.add('start');
  }

  @override
  Future<void> pauseBlocking(Duration d) async => calls.add('pause');
  @override
  Future<void> resumeBlocking() async => calls.add('resume');
  @override
  Future<void> stopBlocking() async => calls.add('stop');
  @override
  Stream<BlockEvent> events() => const Stream.empty();
}

void main() {
  testWidgets('Start focus opens the running session and blocks', (t) async {
    final db = AppDb(NativeDatabase.memory());
    final blocker = FakeBlocker();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, reasons: ['social'])),
        appBlockerProvider.overrideWithValue(blocker),
      ],
      child: const ProdyApp(),
    ));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump();
    // Create a block list like onboarding does.
    final container = ProviderScope.containerOf(t.element(find.byType(ProdyApp)));
    await t.runAsync(() => container.read(blockListsRepoProvider).ensureDefault(categories: ['social']));

    // Nav pill sits at the bottom of the screen.
    final nav = t.getRect(find.bySemanticsLabel('Focus').last);
    debugPrint('nav rect: $nav');
    expect(nav.bottom, greaterThan(700));

    await t.tap(find.bySemanticsLabel('Focus').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('How long?'), findsOneWidget);

    await t.tap(find.text('Start focus'));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 100));
    }
    final s = container.read(sessionProvider);
    debugPrint('session: ${s?.phase} blocker: ${blocker.calls} apps: ${blocker.plan?.resolvedApps(android: true).length}');
    expect(s, isNotNull);
    expect(find.text('Hold to pause'), findsWidgets);
    expect(blocker.calls, contains('start'));

    await t.runAsync(() => container.read(sessionProvider.notifier).end(EndReason.completed));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Done'), findsOneWidget); // C6 summary
    await t.pumpWidget(const SizedBox());
    // Let drift's stream-close timers fire inside fake time, then close for real.
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => db.close());
    await t.pump(const Duration(seconds: 1));
  });
}
