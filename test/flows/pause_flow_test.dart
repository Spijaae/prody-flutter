import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/app/app.dart';
import 'package:prody/app/router.dart';
import 'package:prody/core/rules/session_machine.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/providers.dart';
import 'package:prody/data/settings_repo.dart';
import 'package:prody/features/session/session_controller.dart';

import 'focus_flow_test.dart' show FakeBlocker;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Holds the pause button for [held], in 100 ms frames, then lets go.
Future<void> _hold(WidgetTester t, Duration held) async {
  final g = await t.startGesture(t.getCenter(find.byTooltip('Press and hold to pause')));
  for (var ms = 0; ms < held.inMilliseconds; ms += 100) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await g.up();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('pausing takes a long hold, a reason and a wait', (t) async {
    final db = AppDb(NativeDatabase.memory());
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, reasons: ['social'])),
        appBlockerProvider.overrideWithValue(FakeBlocker()),
      ],
      child: const ProdyApp(),
    ));
    await _settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(ProdyApp)));
    c.read(sessionProvider.notifier).start(title: 'Deep work', minutes: 45).ignore();
    await _settle(t);
    c.read(routerProvider).go('/session');
    await _settle(t);
    SessionPhase phase() => c.read(sessionProvider)!.phase;

    // A 1 s hold (the old rule) no longer does anything.
    await _hold(t, const Duration(seconds: 1));
    expect(find.text('Leave Flux now?'), findsNothing);
    expect(phase(), SessionPhase.running);

    // A full 3 s hold opens the check, which doesn't pause by itself.
    await _hold(t, const Duration(milliseconds: 3300));
    expect(find.text('Leave Flux now?'), findsOneWidget);
    expect(find.text('Pick a reason to pause'), findsOneWidget);
    expect(phase(), SessionPhase.running);

    // A reason starts the visible wait; "Pause anyway" stays locked until it runs out.
    await t.tap(find.text('Got distracted'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Pause anyway in'), findsOneWidget);
    await t.tap(find.textContaining('Pause anyway in'));
    await t.pump(const Duration(milliseconds: 400));
    expect(phase(), SessionPhase.running);
    await t.pump(const Duration(seconds: 11));
    await t.tap(find.text('Pause anyway'));
    await _settle(t);
    expect(phase(), SessionPhase.paused);
    expect(c.read(sessionProvider)!.pauseCount, 1);
    expect(find.textContaining('Flux is waiting'), findsOneWidget);

    // The second pause needs a longer hold (5 s) and says so; "Keep focusing" backs out.
    await t.runAsync(c.read(sessionProvider.notifier).resume);
    await _settle(t);
    await _hold(t, const Duration(milliseconds: 3300));
    expect(find.text('Leaving again?'), findsNothing);
    await _hold(t, const Duration(milliseconds: 5300));
    expect(find.text('Leaving again?'), findsOneWidget);
    expect(find.textContaining('2nd pause'), findsOneWidget);

    // Tired: offers a break instead, which ends on its own.
    await t.tap(find.text("I'm tired"));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Take a 5 min break instead'), findsOneWidget);
    await t.tap(find.text('Keep focusing'));
    await _settle(t);
    expect(phase(), SessionPhase.running);
    expect(c.read(sessionProvider)!.pauseCount, 1);

    await t.runAsync(() => c.read(sessionProvider.notifier).end(EndReason.stoppedEarly));
    await _settle(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => db.close());
    await t.pump(const Duration(seconds: 1));
  });
}
