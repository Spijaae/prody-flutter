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

String _loc(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

void main() {
  testWidgets('nav switches tabs from Focus while a session runs', (t) async {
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

    // Start a session, then leave it for the Focus tab (like "Back to Today").
    c.read(sessionProvider.notifier).start(title: 'Focus', minutes: 45).ignore();
    await _settle(t);
    c.read(routerProvider).go('/focus');
    await _settle(t);
    expect(_loc(c), '/focus');

    for (final (label, path) in [('Today', '/today'), ('Tasks', '/tasks'), ('Insights', '/insights'), ('Me', '/me'), ('Focus', '/focus')]) {
      await t.tap(find.bySemanticsLabel(label).last);
      await _settle(t);
      expect(_loc(c), path, reason: 'tapping $label');
      // What the user sees: only the current tab is visible (others faded to 0).
      final visible = find
          .byType(FadeTransition, skipOffstage: false)
          .evaluate()
          .map((e) => e.widget as FadeTransition)
          .where((f) => f.opacity.value > 0.01);
      final tabFades =
          find.ancestor(of: find.byType(Navigator, skipOffstage: false), matching: find.byType(FadeTransition, skipOffstage: false));
      final tabVisible = tabFades.evaluate().map((e) => (e.widget as FadeTransition).opacity.value).where((o) => o > 0.01).length;
      expect(tabVisible, 1, reason: 'exactly one tab visible after tapping $label (${visible.length} fades > 0)');
    }

    // While a session runs, Focus shows it (no length chips) and the island is not repeated.
    expect(find.text('Back to focus'), findsOneWidget);
    expect(find.text('How long?'), findsNothing);

    c.read(sessionProvider.notifier).end(EndReason.completed).ignore();
    await _settle(t);
    c.read(routerProvider).go('/focus');
    await _settle(t);

    // Custom length sheet covers the nav (root navigator), not the other way round.
    await t.tap(find.text('Custom'));
    await _settle(t);
    final sheetTop = t.getTopLeft(find.text('Focus length')).dy;
    expect(t.getRect(find.bySemanticsLabel('Today').last).top, greaterThan(sheetTop));
    expect(find.bySemanticsLabel('Today').last.hitTestable(), findsNothing, reason: 'nav is under the sheet barrier');

    await t.pumpWidget(const SizedBox());
    // Let drift's stream-close timers fire inside fake time, then close for real.
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => db.close());
    await t.pump(const Duration(seconds: 1));
  });
}
