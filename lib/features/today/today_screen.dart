import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/schedule_rules.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../platform/app_blocker.dart';
import '../focus/start_focus.dart';
import '../session/session_controller.dart';
import '../tasks/quick_add_sheet.dart';
import 'setup_service.dart';

/// Something on today's plan: a task with a time, or a scheduled session occurrence.
class _UpNext {
  const _UpNext({required this.title, required this.start, required this.minutes, this.task, this.schedule});
  final String title;
  final DateTime? start;
  final int minutes;
  final TaskRow? task;
  final ScheduleRow? schedule;
}

final _blockerStatusProvider = FutureProvider<BlockerStatus>((ref) async {
  // Re-check when coming back from Android settings.
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(life.dispose);
  try {
    return await ref.watch(appBlockerProvider).status();
  } catch (_) {
    return BlockerStatus.notSupported;
  }
});

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  final _dismissedMissed = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(ref.read(setupCheckerProvider).check()));
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(minuteProvider).value ?? DateTime.now();
    final settings = ref.watch(appSettingsProvider);
    final tasks = ref.watch(todayTasksProvider).value ?? const <TaskRow>[];
    final allTasks = ref.watch(allTasksProvider).value ?? const <TaskRow>[];
    final schedules = ref.watch(schedulesProvider).value ?? const <ScheduleRow>[];
    final runs = ref.watch(allRunsProvider).value ?? const <SessionRunRow>[];
    final points = ref.watch(pointsProvider).value ?? 0;
    final night = ref.watch(planningNightProvider);
    final session = ref.watch(sessionProvider);
    final blocker = ref.watch(_blockerStatusProvider).value;

    // Today's scheduled occurrences
    final dayStart = DateTime(now.year, now.month, now.day);
    final restDay = settings.isRestDay(now);
    final occ = <(ScheduleRow, DateTime)>[
      if (!restDay)
        for (final s in schedules.where((s) => s.enabled))
          for (final t in ScheduleRules.occurrences(
            weekdaysMask: s.weekdays,
            startMinuteOfDay: s.startMinuteOfDay,
            fromLocal: dayStart,
            toLocal: dayStart.add(const Duration(days: 1)),
          ))
            (s, t),
    ];

    final missed = [
      for (final (s, t) in occ)
        if (!_dismissedMissed.contains('${s.id}$t') &&
            ScheduleRules.isMissed(
              start: t,
              durationMin: s.durationMin,
              now: now,
              runStartsForSchedule: runs.where((r) => r.scheduleId == s.id).map((r) => r.startedAt),
            ))
          (s, t),
    ];

    final upNext = _pickUpNext(now, tasks, occ, runs);
    final isEmpty = allTasks.isEmpty;
    final doneCount = tasks.where((t) => t.doneAt != null).length;

    final header = _Header(
      name: settings.name,
      greeting: Fmt.greeting(now),
      points: points,
      night: night,
      onSearch: () => showSearch(context: context, delegate: _TaskSearch(allTasks)),
      showSearch: !isEmpty,
    );

    final children = <Widget>[
      // A running session shows as the island above the nav pill (SessionMiniBar).
      for (final (s, t) in missed) ...[
        AlertCard(
          icon: PIcons.clock,
          title: 'Missed ${s.name} at ${Fmt.hm(t)}',
          subtitle: 'No penalty. Start it now or change the time.',
          action: 'Reschedule',
          onAction: () {
            setState(() => _dismissedMissed.add('${s.id}$t'));
            context.push('/schedules/${s.id}');
          },
        ),
        const SizedBox(height: 10),
      ],
      if ((blocker == BlockerStatus.needsPermission || blocker == BlockerStatus.stopped) && settings.onboardingDone) ...[
        AlertCard(
          icon: PIcons.shield,
          title: blocker == BlockerStatus.stopped ? 'Blocking stopped' : 'Blocking is off',
          subtitle: blocker == BlockerStatus.stopped
              ? 'Android stopped the blocker. In Accessibility, turn Prody off, then on.'
              : "Sessions run, but apps aren't blocked.",
          action: 'Fix',
          color: PColors.pRed,
          accent: PColors.red,
          onAction: () => ref.read(appBlockerProvider).requestPermission(),
        ),
        const SizedBox(height: 10),
      ],
      if (settings.notificationsSkipped) ...[
        AlertCard(
          icon: PIcons.bell,
          title: 'Reminders are off',
          subtitle: 'Get a nudge 5 minutes before sessions.',
          action: 'Turn on',
          color: PColors.pBlue,
          accent: PColors.navy,
          onAction: () async {
            await ref.read(settingsRepoProvider).update((s) => s.copyWith(notificationsSkipped: false));
            await ref.read(setupCheckerProvider).check();
          },
        ),
        const SizedBox(height: 10),
      ],
      if (night && !isEmpty) ...[
        _WrapUpCard(onTap: () => context.push('/evening')),
        const SizedBox(height: 16),
      ],
      if (isEmpty)
        _EmptyDay(night: night, onAdd: () => showQuickAdd(context, ref))
      else ...[
        if (upNext != null && session == null) ...[
          SessionCard(
            eyebrow: upNext.start == null ? 'Up next' : 'Up next · ${Fmt.hm(upNext.start!)}',
            title: upNext.title,
            subtitle: '${Fmt.duration(upNext.minutes)} focus${upNext.schedule != null ? ' · scheduled' : ''}',
            onPlay: () => startFocus(
              context,
              ref,
              title: upNext.title,
              minutes: upNext.minutes,
              taskId: upNext.task?.id,
              scheduleId: upNext.schedule?.id,
              blockListId: upNext.schedule?.blockListId,
            ),
          ),
          const SizedBox(height: 24),
        ],
        SectionHeader(
          'Today',
          night: night,
          trailing: tasks.isEmpty
              ? null
              : Text('$doneCount of ${tasks.length} done',
                  style: PText.caption.copyWith(fontSize: 13, color: night ? PColors.onNightSub : PColors.sub)),
        ),
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                    child: Text('Nothing planned for today yet.',
                        style: PText.body.copyWith(color: night ? PColors.onNightSub : PColors.sub))),
                PTextButton(
                    label: 'Add a task', color: night ? PColors.onNight : PColors.navy, onPressed: () => showQuickAdd(context, ref)),
              ],
            ),
          ),
        for (var i = 0; i < tasks.length; i++)
          TimelineBlock(
            title: tasks[i].title,
            subtitle: _subtitle(tasks[i]),
            trailing: tasks[i].startAt != null ? Fmt.hm(tasks[i].startAt!) : 'Any',
            priority: tasks[i].priority,
            done: tasks[i].doneAt != null,
            isFocus: tasks[i].focusable && tasks[i].startAt != null && tasks[i].doneAt == null,
            isFirst: i == 0,
            isLast: i == tasks.length - 1,
            onToggle: (v) => ref.read(tasksRepoProvider).setDone(tasks[i].id, v),
            onTap: () => context.push('/tasks/${tasks[i].id}'),
          ),
      ],
      if (isEmpty || ref.watch(setupDoneProvider).value?.length != SetupItem.values.length) ...[
        const SizedBox(height: 16),
        if (isEmpty || _showChecklist(ref)) const _SetupChecklist(),
      ],
    ];

    return PlanningScaffold(
      night: night,
      skyHeight: isEmpty ? 220 : 330,
      sheetTop: isEmpty ? 200 : 248,
      header: header,
      children: children,
    );
  }

  bool _showChecklist(WidgetRef ref) {
    final runs = ref.watch(allRunsProvider).value ?? const [];
    return runs.length < 3; // first days only, then it gets out of the way
  }

  String _subtitle(TaskRow t) {
    if (t.doneAt != null) return '${t.durationMin != null ? '${Fmt.duration(t.durationMin!)} · ' : ''}done';
    if (t.startAt != null && t.durationMin != null) {
      return '${Fmt.hm(t.startAt!)} – ${Fmt.hm(t.startAt!.add(Duration(minutes: t.durationMin!)))}${t.focusable ? ' · focus' : ''}';
    }
    if (t.durationMin != null) return '${Fmt.duration(t.durationMin!)} · P${t.priority}';
    return t.startAt != null ? 'At ${Fmt.hm(t.startAt!)} · P${t.priority}' : 'No time set';
  }

  _UpNext? _pickUpNext(DateTime now, List<TaskRow> tasks, List<(ScheduleRow, DateTime)> occ, List<SessionRunRow> runs) {
    final candidates = <_UpNext>[
      for (final (s, t) in occ)
        if (t.add(Duration(minutes: s.durationMin)).isAfter(now) &&
            !runs.any((r) => r.scheduleId == s.id && !r.startedAt.isBefore(t.subtract(const Duration(minutes: 30)))))
          _UpNext(title: s.name, start: t, minutes: s.durationMin, schedule: s),
      for (final t in tasks)
        if (t.doneAt == null && t.focusable && t.startAt != null && t.startAt!.add(Duration(minutes: t.durationMin ?? 45)).isAfter(now))
          _UpNext(title: t.title, start: t.startAt, minutes: t.durationMin ?? 45, task: t),
    ]..sort((a, b) => a.start!.compareTo(b.start!));
    if (candidates.isNotEmpty) return candidates.first;
    final open = tasks.where((t) => t.doneAt == null && t.focusable).toList()..sort((a, b) => a.priority.compareTo(b.priority));
    if (open.isEmpty) return null;
    return _UpNext(title: open.first.title, start: null, minutes: open.first.durationMin ?? 45, task: open.first);
  }
}

class _Header extends StatelessWidget {
  const _Header(
      {required this.name,
      required this.greeting,
      required this.points,
      required this.night,
      required this.onSearch,
      required this.showSearch});

  final String name;
  final String greeting;
  final int points;
  final bool night;
  final VoidCallback onSearch;
  final bool showSearch;

  @override
  Widget build(BuildContext context) {
    final fg = night ? PColors.onNight : PColors.navy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 57, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FluxAvatar(mood: night ? FluxMood.sleepy : FluxMood.idle),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(greeting, style: PText.caption.copyWith(color: fg.withValues(alpha: 0.75))),
                    Text(
                      name.isEmpty ? 'Hello' : name,
                      style: PText.title1.copyWith(fontSize: 26, height: 1.1, color: fg),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Semantics(
                label: '$points points',
                excludeSemantics: true,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    children: [
                      Container(width: 14, height: 14, decoration: const BoxDecoration(color: PColors.yellow, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text('$points pts', style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: PColors.navy)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (showSearch) ...[
            const SizedBox(height: 24),
            Semantics(
              button: true,
              label: 'Search tasks',
              child: InkWell(
                onTap: onSearch,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white),
                  ),
                  child: Row(
                    children: [
                      const PIcon(PIcons.search, size: 20),
                      const SizedBox(width: 10),
                      Text('Search tasks and sessions', style: PText.body.copyWith(fontSize: 15, color: PColors.sub)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WrapUpCard extends StatelessWidget {
  const _WrapUpCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(PRadius.r16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PRadius.r16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const PIcon(PIcons.moon, color: PColors.moon),
                const SizedBox(width: 12),
                Expanded(child: Text('Wrap up the day', style: PText.bodyStrong.copyWith(color: PColors.onNight))),
                const PIcon(PIcons.chevR, size: 18, color: PColors.onNightSub),
              ],
            ),
          ),
        ),
      );
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.onAdd, this.night = false});
  final VoidCallback onAdd;
  final bool night;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const SizedBox(height: 12),
          const FluxArt(width: 140, bob: true),
          const SizedBox(height: 12),
          Text('Your day is clear.', style: PText.title2.copyWith(color: night ? PColors.onNight : null), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Add the three things you most want to finish today.',
            style: PText.body.copyWith(color: night ? PColors.onNightSub : PColors.body),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Center(
            child: SizedBox(
              width: 220,
              child: night
                  ? PrimaryButton.onNight(label: 'Add a task', onPressed: onAdd)
                  : PrimaryButton(label: 'Add a task', onPressed: onAdd),
            ),
          ),
        ],
      );
}

class _SetupChecklist extends ConsumerWidget {
  const _SetupChecklist();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = ref.watch(setupDoneProvider).value ?? const <String>{};
    final open = SetupItem.values.where((i) => !done.contains(i.key)).toList();
    if (open.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
      decoration: BoxDecoration(
        color: PColors.card,
        borderRadius: BorderRadius.circular(PRadius.r24),
        border: Border.all(color: PColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(child: Text('Finish setting up', style: PText.bodyStrong.copyWith(fontWeight: FontWeight.w700))),
                Text('${done.length} of ${SetupItem.values.length}', style: PText.caption.copyWith(fontSize: 13, color: PColors.sub)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ThinProgress(value: done.length / SetupItem.values.length, color: PColors.yellow, track: PColors.line, height: 6),
          ),
          const SizedBox(height: 6),
          for (final i in open.take(3))
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 48,
                leading: PIcon(_iconFor(i), size: 22, color: PColors.navy),
                title: Text(i.label, style: PText.body.copyWith(fontSize: 15)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('+50 pts', style: PText.micro.copyWith(fontWeight: FontWeight.w700, color: PColors.navy)),
                    const SizedBox(width: 4),
                    const PIcon(PIcons.chevR, size: 18, color: PColors.sub),
                  ],
                ),
                onTap: () => _go(context, ref, i),
              ),
            ),
        ],
      ),
    );
  }

  PIcons _iconFor(SetupItem i) => switch (i) {
        SetupItem.tasks => PIcons.tasks,
        SetupItem.blocking => PIcons.shield,
        SetupItem.notifications => PIcons.bell,
        SetupItem.blocklist => PIcons.lock,
        SetupItem.schedule => PIcons.calendar,
      };

  Future<void> _go(BuildContext context, WidgetRef ref, SetupItem i) async {
    switch (i) {
      case SetupItem.tasks:
        await showQuickAdd(context, ref);
      case SetupItem.blocking:
        await ref.read(appBlockerProvider).requestPermission();
      case SetupItem.notifications:
        await ref.read(settingsRepoProvider).update((s) => s.copyWith(notificationsSkipped: false));
        await ref.read(setupCheckerProvider).check();
        return;
      case SetupItem.blocklist:
        final id = await ref.read(blockListsRepoProvider).ensureDefault();
        if (context.mounted) await context.push('/blocklists/$id');
      case SetupItem.schedule:
        await context.push('/schedules/new');
    }
    await ref.read(setupCheckerProvider).check();
  }
}

class _TaskSearch extends SearchDelegate<void> {
  _TaskSearch(this.tasks) : super(searchFieldLabel: 'Search tasks');
  final List<TaskRow> tasks;

  @override
  List<Widget>? buildActions(BuildContext context) => [
        if (query.isNotEmpty) IconButton(tooltip: 'Clear', onPressed: () => query = '', icon: const PIcon(PIcons.close)),
      ];

  @override
  Widget? buildLeading(BuildContext context) =>
      IconButton(tooltip: 'Back', onPressed: () => close(context, null), icon: const PIcon(PIcons.chevL));

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final q = query.trim().toLowerCase();
    final hits = tasks.where((t) => q.isEmpty || t.title.toLowerCase().contains(q) || (t.note ?? '').toLowerCase().contains(q)).toList();
    if (hits.isEmpty) {
      return Center(child: Text('No tasks match "$query".', style: PText.body.copyWith(color: PColors.sub)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: hits.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final t = hits[i];
        return Consumer(
          builder: (context, ref, _) => TaskCard(
            title: t.title,
            priority: t.priority,
            meta: t.date == null ? 'No date' : Fmt.relDay(t.date!, DateTime.now()),
            done: t.doneAt != null,
            onToggle: (v) => ref.read(tasksRepoProvider).setDone(t.id, v),
            onTap: () {
              close(context, null);
              context.push('/tasks/${t.id}');
            },
          ),
        );
      },
    );
  }
}
