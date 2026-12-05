import 'dart:convert';

import 'package:drift/drift.dart';

import 'db.dart';

/// Single settings object, stored key-value (one row per field, JSON values).
class AppSettings {
  const AppSettings({
    this.name = '',
    this.reasons = const [],
    this.eveningStartMinute = 1140,
    this.reminderLeadMin = 5,
    this.restDays = 0,
    this.onboardingDone = false,
    this.setupItemsDone = const [],
    this.notificationsSkipped = false,
    this.defaultFocusMin = 45,
    this.defaultBreakMin = 5,
    this.startWithWindows = false,
  });

  final String name;
  final List<String> reasons;
  final int eveningStartMinute;
  final int reminderLeadMin;

  /// Bitmask Mon=1 … Sun=64, at most 2 bits set.
  final int restDays;
  final bool onboardingDone;
  final List<String> setupItemsDone;
  final bool notificationsSkipped;
  final int defaultFocusMin;
  final int defaultBreakMin;
  final bool startWithWindows;

  bool isRestDay(DateTime local) => restDays & (1 << (local.weekday - 1)) != 0;

  AppSettings copyWith({
    String? name,
    List<String>? reasons,
    int? eveningStartMinute,
    int? reminderLeadMin,
    int? restDays,
    bool? onboardingDone,
    List<String>? setupItemsDone,
    bool? notificationsSkipped,
    int? defaultFocusMin,
    int? defaultBreakMin,
    bool? startWithWindows,
  }) =>
      AppSettings(
        name: name ?? this.name,
        reasons: reasons ?? this.reasons,
        eveningStartMinute: eveningStartMinute ?? this.eveningStartMinute,
        reminderLeadMin: reminderLeadMin ?? this.reminderLeadMin,
        restDays: restDays ?? this.restDays,
        onboardingDone: onboardingDone ?? this.onboardingDone,
        setupItemsDone: setupItemsDone ?? this.setupItemsDone,
        notificationsSkipped: notificationsSkipped ?? this.notificationsSkipped,
        defaultFocusMin: defaultFocusMin ?? this.defaultFocusMin,
        defaultBreakMin: defaultBreakMin ?? this.defaultBreakMin,
        startWithWindows: startWithWindows ?? this.startWithWindows,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'reasons': reasons,
        'eveningStartMinute': eveningStartMinute,
        'reminderLeadMin': reminderLeadMin,
        'restDays': restDays,
        'onboardingDone': onboardingDone,
        'setupItemsDone': setupItemsDone,
        'notificationsSkipped': notificationsSkipped,
        'defaultFocusMin': defaultFocusMin,
        'defaultBreakMin': defaultBreakMin,
        'startWithWindows': startWithWindows,
      };

  static AppSettings fromMap(Map<String, Object?> m) {
    const d = AppSettings();
    T v<T>(String k, T fallback) {
      final x = m[k];
      return x is T ? x : fallback;
    }

    List<String> list(String k) => (m[k] is List) ? (m[k]! as List).whereType<String>().toList() : const [];
    return AppSettings(
      name: v('name', d.name),
      reasons: list('reasons'),
      eveningStartMinute: v('eveningStartMinute', d.eveningStartMinute),
      reminderLeadMin: v('reminderLeadMin', d.reminderLeadMin),
      restDays: v('restDays', d.restDays),
      onboardingDone: v('onboardingDone', d.onboardingDone),
      setupItemsDone: list('setupItemsDone'),
      notificationsSkipped: v('notificationsSkipped', d.notificationsSkipped),
      defaultFocusMin: v('defaultFocusMin', d.defaultFocusMin),
      defaultBreakMin: v('defaultBreakMin', d.defaultBreakMin),
      startWithWindows: v('startWithWindows', d.startWithWindows),
    );
  }
}

class SettingsRepo {
  SettingsRepo(this.db);
  final AppDb db;

  Stream<AppSettings> watch() => db.select(db.settings).watch().map(_fromRows);

  Future<AppSettings> get() async => _fromRows(await db.select(db.settings).get());

  Future<void> save(AppSettings s) => db.batch((b) {
        for (final e in s.toMap().entries) {
          b.insert(
            db.settings,
            SettingsCompanion.insert(key: e.key, value: jsonEncode(e.value)),
            mode: InsertMode.insertOrReplace,
          );
        }
      });

  Future<void> update(AppSettings Function(AppSettings) f) async => save(f(await get()));

  AppSettings _fromRows(List<SettingRow> rows) =>
      AppSettings.fromMap({for (final r in rows) r.key: jsonDecode(r.value)});
}
