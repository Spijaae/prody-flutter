import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'data/db.dart';
import 'data/providers.dart';
import 'data/settings_repo.dart';
import 'platform/app_blocker.dart';
import 'platform/notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && Platform.isAndroid) {
    // Keep a local record of errors so a crash on the phone can be copied from Me → Crash log.
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      unawaited(AndroidBlocker.logError(d.exception, d.stack));
      previous?.call(d);
    };
    PlatformDispatcher.instance.onError = (e, st) {
      unawaited(AndroidBlocker.logError(e, st));
      return true;
    };
  }

  if (!kIsWeb && Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(420, 880),
        minimumSize: Size(360, 640),
        center: true,
        title: 'Prody',
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }

  final db = AppDb();
  final settings = await SettingsRepo(db).get();
  try {
    await Notifications.instance.init();
  } catch (e, st) {
    debugPrint('Notifications init failed: $e');
    if (!kIsWeb && Platform.isAndroid) unawaited(AndroidBlocker.logError(e, st));
  }

  runApp(
    ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: const ProdyApp(),
    ),
  );
}
