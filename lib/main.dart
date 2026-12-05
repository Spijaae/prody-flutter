import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'data/db.dart';
import 'data/providers.dart';
import 'data/settings_repo.dart';
import 'platform/notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
  await Notifications.instance.init();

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
