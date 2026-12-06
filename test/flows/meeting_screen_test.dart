import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/app/app.dart';
import 'package:prody/app/router.dart';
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

void main() {
  testWidgets('meeting notes: action items become tasks', (t) async {
    final db = AppDb(NativeDatabase.memory());
    t.view.physicalSize = const Size(390, 1600);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, name: 'Akash', reasons: ['social'])),
        appBlockerProvider.overrideWithValue(FakeBlocker()),
      ],
      child: const ProdyApp(),
    ));
    await _settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(ProdyApp)));
    await t.runAsync(() => SettingsRepo(db).save(const AppSettings(onboardingDone: true, name: 'Akash', reasons: ['social'])));
    final id = (await t.runAsync(() => c.read(meetingsRepoProvider).add(
          title: 'Launch sync',
          at: DateTime.now(),
          transcript: "Rhea: Can you send the deck to the team?\nAkash: Sure, tomorrow.\nAkash: I'll book the demo room by Friday.\nRhea: We need to update the screenshots in the listing.",
        )))!;
    c.read(routerProvider).go('/meetings');
    await _settle(t);
    c.read(routerProvider).go('/meetings/$id');
    await _settle(t);
    expect(find.text('Action items'), findsOneWidget);
    // Akash's two items start ticked; the team one doesn't.
    expect(find.text('Add 2 to tasks'), findsOneWidget);
    await t.tap(find.text('Update the screenshots in the listing'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Add 3 to tasks'), findsOneWidget);
    await t.tap(find.text('Add 3 to tasks'));
    await _settle(t);
    final tasks = (await t.runAsync(() => db.select(db.tasks).get()))!;
    expect(tasks.map((x) => x.title).toSet(), {'Send the deck to the team', 'Book the demo room', 'Update the screenshots in the listing'});
    expect(tasks.firstWhere((x) => x.title == 'Book the demo room').note, contains('From "Launch sync"'));
    expect(find.text('Tick items to add them'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => db.close());
    await t.pump(const Duration(seconds: 1));
  });
}
