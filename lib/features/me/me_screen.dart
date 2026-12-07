import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/flux.dart';
import '../../core/rules/schedule_rules.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/backup.dart';
import '../../data/providers.dart';
import '../../data/settings_repo.dart';
import '../../platform/app_blocker.dart';
import '../../platform/notifications.dart';
import '../../platform/startup.dart';
import '../schedules/schedule_service.dart';
import '../session/session_controller.dart';
import '../../sync/sync_controller.dart';
import '../today/setup_service.dart';

final _blockerStatusProvider = FutureProvider.autoDispose<BlockerStatus>((ref) async {
  // Re-check when coming back from Android settings.
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(life.dispose);
  try {
    return await ref.read(appBlockerProvider).status();
  } catch (_) {
    return BlockerStatus.notSupported;
  }
});

/// Refreshed when the app comes back to the front (app.dart), e.g. after a trip to system settings.
final notificationHealthProvider = FutureProvider.autoDispose<NotificationHealth>((ref) => Notifications.instance.health());

final _crashLogProvider = FutureProvider.autoDispose<String?>((ref) async {
  if (kIsWeb || !Platform.isAndroid) return null;
  return AndroidBlocker.crashLog();
});

/// E3: Flux home + growth, settings card, export/import.
class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final flux = ref.watch(fluxProvider);
    final points = ref.watch(pointsProvider).value ?? 0;
    final lists = ref.watch(blockListsProvider).value ?? const [];
    final blocker = ref.watch(_blockerStatusProvider).value;
    final repo = ref.read(settingsRepoProvider);
    Future<void> upd(AppSettings Function(AppSettings) f) => repo.update(f);

    return PlanningScaffold(
      skyHeight: 380,
      sheetTop: 330,
      showSun: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenTitle(settings.name.isEmpty ? 'Me' : settings.name),
          const SizedBox(height: 8),
          Center(child: FluxArt(stage: flux.stage, width: 190, bob: true)),
        ],
      ),
      children: [
        PCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Flux · ${flux.stage.label}', style: PText.headline.copyWith(color: PColors.ink))),
                  Text('Stage ${flux.stage.number} of ${FluxRules.stageCount}', style: PText.caption.copyWith(color: PColors.sub)),
                ],
              ),
              const SizedBox(height: 10),
              ThinProgress(value: flux.progress),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: InlineStat(value: Fmt.total(flux.totalMin), label: 'focused in total')),
                  const SizedBox(width: 8),
                  Flexible(child: InlineStat(value: '$points', label: 'points', color: PColors.navy)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: InlineStat(
                      value: flux.next == null ? '—' : (flux.minutesToNext == null ? '1 session' : Fmt.total(flux.minutesToNext!)),
                      label: flux.next == null ? 'fully grown' : 'to ${flux.next!.label}',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader('Your day'),
        PCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              SettingRow(
                  icon: PIcons.user,
                  label: 'Name',
                  value: settings.name.isEmpty ? 'Add' : settings.name,
                  onTap: () => _editName(context, ref, settings.name)),
              SettingRow(
                icon: PIcons.moon,
                label: 'Evening starts',
                value: Fmt.hmOfMinute(settings.eveningStartMinute),
                onTap: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: settings.eveningStartMinute ~/ 60, minute: settings.eveningStartMinute % 60),
                    builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
                  );
                  if (t != null) await upd((s) => s.copyWith(eveningStartMinute: t.hour * 60 + t.minute));
                },
              ),
              SettingRow(
                icon: PIcons.coffee,
                label: 'Rest days',
                value: settings.restDays == 0 ? 'None' : Fmt.weekdays(settings.restDays),
                onTap: () => showPSheet<void>(context, (_) => const _RestDaysSheet()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader('Focus'),
        PCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              SettingRow(
                icon: PIcons.timer,
                label: 'Default focus',
                value: Fmt.duration(settings.defaultFocusMin),
                onTap: () async {
                  final v = await _pick(context, 'Default focus', const [25, 30, 45, 60, 90], Fmt.duration, settings.defaultFocusMin);
                  if (v != null) await upd((s) => s.copyWith(defaultFocusMin: v));
                },
              ),
              SettingRow(
                icon: PIcons.bell,
                label: 'Notifications',
                value: switch (ref.watch(notificationHealthProvider).value) {
                  null => null,
                  NotificationHealth(allowed: false) => 'Off · Fix',
                  NotificationHealth(allGood: false) => 'May be late · Fix',
                  _ => 'On · Test',
                },
                onTap: () => _fixOrTestNotifications(context, ref),
              ),
              SettingRow(
                icon: PIcons.shield,
                label: 'Block lists',
                value: lists.isEmpty ? 'Set up' : lists.map((l) => l.list.name).join(', '),
                onTap: () async {
                  if (lists.length <= 1) {
                    final id = lists.isEmpty ? await ref.read(blockListsRepoProvider).ensureDefault() : lists.first.list.id;
                    if (context.mounted) await context.push('/blocklists/$id');
                    return;
                  }
                  final id = await showModalBottomSheet<String>(
                    context: context,
                    useRootNavigator: true,
                    builder: (ctx) => SafeArea(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final l in lists)
                          ListTile(
                              title: Text(l.list.name), subtitle: Text('${l.count} items'), onTap: () => Navigator.pop(ctx, l.list.id)),
                      ]),
                    ),
                  );
                  if (id != null && context.mounted) await context.push('/blocklists/$id');
                },
              ),
              SettingRow(
                icon: PIcons.lock,
                label: 'App blocking',
                value: switch (blocker) {
                  null => '…',
                  BlockerStatus.ready => 'On',
                  BlockerStatus.notSupported => 'Not on this device',
                  BlockerStatus.stopped => 'Stopped · Fix',
                  _ => 'Off · Fix',
                },
                onTap: blocker == null || blocker == BlockerStatus.ready || blocker == BlockerStatus.notSupported
                    ? null
                    : () async {
                        await ref.read(appBlockerProvider).requestPermission();
                        ref.invalidate(_blockerStatusProvider);
                        await ref.read(setupCheckerProvider).check();
                      },
              ),
              SettingRow(
                icon: PIcons.bell,
                label: 'Notifications',
                onTap: () async {
                  final ok = await Notifications.instance.requestPermission();
                  await ref.read(setupCheckerProvider).check();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Notifications are on.' : 'Turn on notifications for Prody in system settings.')));
                  }
                },
              ),
              if (defaultTargetPlatform == TargetPlatform.windows && !kIsWeb)
                SettingRow(
                  icon: PIcons.sun,
                  label: 'Start with Windows',
                  trailing: Switch(
                    value: settings.startWithWindows,
                    onChanged: (v) async {
                      final ok = await WindowsStartup.set(v);
                      if (ok) await upd((s) => s.copyWith(startWithWindows: v));
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionHeader('Your data'),
        PCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              SettingRow(
                icon: PIcons.chat,
                label: 'Meeting notes',
                value: switch (ref.watch(meetingsProvider).value?.length ?? 0) {
                  0 => 'New',
                  1 => '1 meeting',
                  final n => '$n meetings',
                },
                onTap: () => context.push('/meetings'),
              ),
              SettingRow(
                icon: PIcons.steps,
                label: 'Sync over Wi-Fi',
                value: switch (ref.watch(syncPeersProvider).value?.length ?? 0) {
                  0 => 'Off',
                  1 => '1 device',
                  final n => '$n devices',
                },
                onTap: () => context.push('/sync'),
              ),
              SettingRow(icon: PIcons.flag, label: 'Export backup', onTap: () => _export(context, ref)),
              SettingRow(icon: PIcons.calendar, label: 'Import backup', onTap: () => _import(context, ref)),
              if (ref.watch(_crashLogProvider).value != null)
                SettingRow(icon: PIcons.shield, label: 'Copy crash log', value: 'Then clear', onTap: () => _copyCrashLog(context, ref)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text('Everything stays on your devices. No account, no cloud.',
            style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub), textAlign: TextAlign.center),
      ],
    );
  }

  Future<void> _editName(BuildContext context, WidgetRef ref, String current) async {
    final c = TextEditingController(text: current);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
            controller: c, autofocus: true, textCapitalization: TextCapitalization.words, onSubmitted: (s) => Navigator.pop(ctx, s)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) await ref.read(settingsRepoProvider).update((s) => s.copyWith(name: v.trim()));
  }

  Future<void> _copyCrashLog(BuildContext context, WidgetRef ref) async {
    final log = await AndroidBlocker.crashLog();
    if (log == null) return;
    await Clipboard.setData(ClipboardData(text: log));
    await AndroidBlocker.clearCrashLog();
    ref.invalidate(_crashLogProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Crash log copied. Paste it in a message to share it.')));
    }
  }

  /// Fixes the first thing that stops notifications arriving on time; when all is well, sends a test.
  Future<void> _fixOrTestNotifications(BuildContext context, WidgetRef ref) async {
    void say(String text) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }

    final n = Notifications.instance;
    var h = await n.health();
    if (!h.allowed) {
      await n.requestPermission();
      h = await n.health();
      if (!h.allowed) {
        await n.openSettings();
        say('Turn on notifications for Prody, then come back.');
      }
    } else if (!h.exactAlarms) {
      await AndroidBlocker.openSetting('exactAlarm');
      say('Allow alarms and reminders, so reminders arrive on the minute.');
    } else if (!h.backgroundOk) {
      await AndroidBlocker.openSetting('batteryAsk');
      say('Allow it, so reminders still arrive when Prody is closed.');
    } else {
      await n.sendTest();
      say('Sent one now. Lock your phone: a scheduled one arrives in 30 seconds.');
    }
    ref.invalidate(notificationHealthProvider);
    await ref.read(setupCheckerProvider).check();
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final json = await Backup(ref.read(dbProvider)).exportJson();
    final name = 'prody-backup-${DateTime.now().toIso8601String().substring(0, 10)}.json';
    try {
      final loc = await getSaveLocation(suggestedName: name, acceptedTypeGroups: const [
        XTypeGroup(label: 'JSON', extensions: ['json'])
      ]);
      if (loc == null) return;
      await XFile.fromData(utf8.encode(json), mimeType: 'application/json', name: name).saveTo(loc.path);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup saved.')));
    } on UnimplementedError {
      // Android has no save dialog in file_selector: copy to clipboard instead.
      await Clipboard.setData(ClipboardData(text: json));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Backup copied. Paste it into a note or file to keep it.')));
      }
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    if (ref.read(sessionProvider) != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Finish your focus session first.')));
      return;
    }
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'JSON', extensions: ['json'], mimeTypes: ['application/json'])
    ]);
    if (f == null || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Replace everything?'),
        content: const Text('Your tasks, sessions, points and settings on this device will be replaced by the backup.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep current data')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Replace')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Backup(ref.read(dbProvider)).importJson(await f.readAsString());
      await ref.read(scheduleServiceProvider).sync();
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup restored.')));
    } on FormatException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<int?> _pick(BuildContext context, String title, List<int> values, String Function(int) label, int current) =>
      showModalBottomSheet<int>(
        context: context,
        useRootNavigator: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(padding: const EdgeInsets.all(16), child: Text(title, style: PText.headline)),
              for (final v in values)
                ListTile(
                  title: Text(label(v)),
                  trailing: v == current ? const PIcon(PIcons.check, size: 18, color: PColors.navy) : null,
                  onTap: () => Navigator.pop(ctx, v),
                ),
            ],
          ),
        ),
      );
}

class _RestDaysSheet extends ConsumerWidget {
  const _RestDaysSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appSettingsProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Rest days', style: PText.title2.copyWith(color: PColors.ink)),
          const SizedBox(height: 6),
          Text('Up to 2 a week. No scheduled sessions, no reminders.', style: PText.body.copyWith(color: PColors.body)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(Fmt.weekdayNames[d - 1]),
                  selected: s.restDays & ScheduleRules.bitFor(d) != 0,
                  onSelected: (_) async {
                    await ref.read(settingsRepoProvider).update((x) => x.copyWith(restDays: ScheduleRules.toggleRestDay(x.restDays, d)));
                    await ref.read(scheduleServiceProvider).sync();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
