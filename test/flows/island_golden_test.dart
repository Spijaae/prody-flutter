// Screenshot helper (not a golden): writes PNGs to build/shots for a visual check.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/app/app.dart';
import 'package:prody/app/router.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/providers.dart';
import 'package:prody/data/settings_repo.dart';
import 'package:prody/features/session/session_controller.dart';
import 'package:prody/features/onboarding/onboarding_screens.dart';

import 'focus_flow_test.dart' show FakeBlocker;

const _shotKey = Key('shot');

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

Future<void> _shot(WidgetTester t, String name) async {
  await t.runAsync(() async {
    final ro = t.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
    final img = await ro.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/shots').createSync(recursive: true);
    File('build/shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('shots', (t) async {
    if (Platform.environment['PRODY_SHOTS'] != '1') return;
    await t.runAsync(_loadFonts);
    final db = AppDb(NativeDatabase.memory());
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true, reasons: ['social'])),
        appBlockerProvider.overrideWithValue(FakeBlocker()),
      ],
      child: const RepaintBoundary(key: _shotKey, child: ProdyApp()),
    ));
    await _settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(ProdyApp)));
    await t.runAsync(() => c.read(sessionProvider.notifier).start(title: 'Design review', minutes: 45));
    c.read(routerProvider).go('/today');
    await _settle(t);
    await _shot(t, 'island_today');
    c.read(routerProvider).go('/session');
    await _settle(t);
    await _shot(t, 'c3_running');
    c.read(routerProvider).go('/onboarding/flux');
    await _settle(t);
    await _shot(t, 'a4_flux');
    await t.runAsync(c.read(sessionProvider.notifier).pause);
    c.read(routerProvider).go('/tasks');
    await _settle(t);
    await _shot(t, 'island_paused');
    await t.pumpWidget(const RepaintBoundary(key: _shotKey, child: MaterialApp(home: WelcomeScreen())));
    await _settle(t);
    await _shot(t, 'welcome');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => db.close());
    await t.pump(const Duration(seconds: 1));
  });
}
