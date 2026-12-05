import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/schedule_rules.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/sky.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../focus/start_focus.dart';
import 'quick_add_sheet.dart';

/// B2 Tasks list and B5 calendar.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key, this.calendar = false});
  final bool calendar;

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  late bool _calendar = widget.calendar;
  DateTime _selected = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Stack(
        children: [
          Positioned(left: 0, right: 0, top: 0, child: SkyHeader(height: 190 + top, showSun: false, leftCloud: false)),
          PhoneColumn(
            child: Column(
              children: [
                SizedBox(height: top + 47),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 17, 20, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(_calendar ? Fmt.month(_selected) : 'Tasks',
                              style: PText.title1.copyWith(fontSize: 30, color: PColors.navy)),
                        ),
                      ),
                      SegmentedToggle<bool>(
                        values: const [false, true],
                        selected: _calendar,
                        iconOnlyWhenOff: true,
                        labelOf: (v) => v ? 'Calendar' : 'List',
                        iconOf: (v) => v ? PIcons.calendar : PIcons.tasks,
                        onChanged: (v) => setState(() => _calendar = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: PColors.bg,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(PRadius.r32)),
                    ),
                    child:
                        _calendar ? _CalendarView(selected: _selected, onSelect: (d) => setState(() => _selected = d)) : const _ListView(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ListView extends ConsumerWidget {
  const _ListView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(allTasksProvider);
    final now = ref.watch(minuteProvider).value ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return tasks.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text("Couldn't load tasks: $e")),
      data: (all) {
        // Hide tasks finished before today.
        final visible = all.where((t) => t.doneAt == null || !t.doneAt!.isBefore(today)).toList();
        final groups = <String, List<TaskRow>>{};
        final groupDate = <String, DateTime?>{};
        for (final t in visible) {
          final d = t.date;
          String key;
          if (d == null) {
            key = 'Someday';
          } else if (d.isBefore(today) && t.doneAt == null) {
            key = 'Overdue';
          } else {
            key = Fmt.relDay(d, now);
          }
          (groups[key] ??= []).add(t);
          groupDate.putIfAbsent(key, () => d);
        }
        final order = groups.keys.toList()
          ..sort((a, b) {
            int rank(String k) => k == 'Overdue' ? 0 : (k == 'Someday' ? 2 : 1);
            final r = rank(a).compareTo(rank(b));
            if (r != 0) return r;
            final da = groupDate[a], db = groupDate[b];
            if (da == null || db == null) return 0;
            return da.compareTo(db);
          });
        return ListView(
          padding: EdgeInsets.fromLTRB(20, 22, 20, MediaQuery.paddingOf(context).bottom + PSpace.s24),
          children: [
            _QuickAddField(onTap: () => showQuickAdd(context, ref)),
            const SizedBox(height: 16),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text('No tasks yet. Add one above, like "Call bank P2 5pm".',
                    style: PText.body.copyWith(color: PColors.sub), textAlign: TextAlign.center),
              ),
            for (final k in order) ...[
              SectionHeader(
                k,
                count: k == 'Today' ? groups[k]!.where((t) => t.doneAt == null).length : null,
                trailing: (groupDate[k] != null && k != 'Today' && k != 'Overdue')
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        // Neutral: a future date is information, not a warning (red reads as overdue).
                        decoration: BoxDecoration(color: PColors.pBlue, borderRadius: BorderRadius.circular(12)),
                        child: Text(Fmt.dayMonth(groupDate[k]!),
                            style: PText.micro.copyWith(fontWeight: FontWeight.w700, color: PColors.navy)),
                      )
                    : null,
              ),
              for (final t in groups[k]!) ...[
                TaskCard(
                  title: t.title,
                  priority: t.priority,
                  meta: _meta(t),
                  done: t.doneAt != null,
                  onToggle: (v) => ref.read(tasksRepoProvider).setDone(t.id, v),
                  onPlay: t.focusable ? () => startTaskFocus(context, ref, t) : null,
                  onTap: () => context.push('/tasks/${t.id}'),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 14),
            ],
          ],
        );
      },
    );
  }

  static String _meta(TaskRow t) {
    final s = t.startAt;
    final d = t.durationMin;
    if (s != null && d != null) return '${Fmt.hm(s)} – ${Fmt.hm(s.add(Duration(minutes: d)))} · ${Fmt.durShort(d)}';
    if (s != null) return 'At ${Fmt.hm(s)}';
    if (d != null) return Fmt.duration(d);
    return 'No time set';
  }
}

class _QuickAddField extends StatelessWidget {
  const _QuickAddField({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Add a task',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(26),
          child: Container(
            height: 52,
            padding: const EdgeInsets.only(left: 16, right: 6),
            decoration: BoxDecoration(
              color: PColors.card,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: PColors.line),
            ),
            child: Row(
              children: [
                Expanded(child: Text('Add a task · "Call bank P2 5pm"', style: PText.body.copyWith(fontSize: 15, color: PColors.sub))),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: PColors.navy,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: PColors.navyD, offset: Offset(0, 3)),
                      BoxShadow(color: Color(0x2E1E3A8A), offset: Offset(0, 10), blurRadius: 20)
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const PIcon(PIcons.plus, size: 22, color: PColors.onNight),
                ),
              ],
            ),
          ),
        ),
      );
}

/// B5: week strip, hour grid, colour blocks, red now-line.
class _CalendarView extends ConsumerWidget {
  const _CalendarView({required this.selected, required this.onSelect});
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  static const _hourH = 64.0;
  static const _firstHour = 6;
  static const _lastHour = 24;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allTasksProvider).value ?? const <TaskRow>[];
    final schedules = ref.watch(schedulesProvider).value ?? const <ScheduleRow>[];
    final settings = ref.watch(appSettingsProvider);
    final now = ref.watch(minuteProvider).value ?? DateTime.now();
    final day = DateTime(selected.year, selected.month, selected.day);
    final monday = day.subtract(Duration(days: day.weekday - 1));
    final week = List.generate(7, (i) => DateTime(monday.year, monday.month, monday.day + i));
    bool hasItems(DateTime d) =>
        all.any((t) => t.date != null && t.date!.year == d.year && t.date!.month == d.month && t.date!.day == d.day);

    final dayTasks = all.where((t) => t.date != null && t.date!.isAtSameMomentAs(day)).toList();
    final timed = dayTasks.where((t) => t.startAt != null).toList();
    final untimed = dayTasks.where((t) => t.startAt == null).toList();
    final occ = [
      if (!settings.isRestDay(day))
        for (final s in schedules.where((s) => s.enabled))
          for (final t in ScheduleRules.occurrences(
            weekdaysMask: s.weekdays,
            startMinuteOfDay: s.startMinuteOfDay,
            fromLocal: day,
            toLocal: day.add(const Duration(days: 1)),
          ))
            (s, t),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous week',
                onPressed: () => onSelect(day.subtract(const Duration(days: 7))),
                icon: const PIcon(PIcons.chevL, size: 18, color: PColors.sub),
              ),
              for (final d in week)
                Expanded(
                  child: Semantics(
                    selected: d == day,
                    button: true,
                    label: Fmt.weekdayDayMonth(d),
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: () => onSelect(d),
                      child: AnimatedContainer(
                        duration: PMotion.state,
                        height: 66,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: d == day ? PColors.navy : Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: d == day ? const [BoxShadow(color: PColors.navyD, offset: Offset(0, 4))] : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(Fmt.weekdayLetters[d.weekday - 1],
                                style: PText.micro.copyWith(color: d == day ? PColors.onNightSub : PColors.sub)),
                            Text('${d.day}', style: PText.headline.copyWith(color: d == day ? PColors.onNight : PColors.ink)),
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.only(top: 2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hasItems(d) && d != day ? PColors.navy : Colors.transparent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Next week',
                onPressed: () => onSelect(day.add(const Duration(days: 7))),
                icon: const PIcon(PIcons.chevR, size: 18, color: PColors.sub),
              ),
            ],
          ),
        ),
        if (untimed.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final t in untimed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(t.title, style: PText.micro.copyWith(decoration: t.doneAt != null ? TextDecoration.lineThrough : null)),
                      backgroundColor: PColors.priorityTint(t.priority),
                      side: BorderSide.none,
                      onPressed: () => context.push('/tasks/${t.id}'),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: ScrollController(initialScrollOffset: ((now.hour - _firstHour - 1).clamp(0, 18)) * _hourH),
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + PSpace.s24),
            child: SizedBox(
              height: (_lastHour - _firstHour) * _hourH,
              child: LayoutBuilder(
                builder: (context, c) {
                  double y(DateTime t) => ((t.hour - _firstHour) + t.minute / 60) * _hourH;
                  const left = 70.0;
                  final w = c.maxWidth - left - 20;
                  return Stack(
                    children: [
                      for (var h = _firstHour; h < _lastHour; h++)
                        Positioned(
                          top: (h - _firstHour) * _hourH,
                          left: 20,
                          right: 20,
                          child: Row(
                            children: [
                              SizedBox(
                                  width: 46,
                                  child: Text(Fmt.hmOfMinute(h * 60),
                                      style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub))),
                              Expanded(child: Container(height: 1, color: PColors.line)),
                            ],
                          ),
                        ),
                      for (final (s, t) in occ)
                        _block(
                          top: y(t) + 6,
                          left: left,
                          width: w,
                          height: (s.durationMin / 60 * _hourH - 8).clamp(36, 400),
                          title: s.name,
                          trailing: 'Focus · ${Fmt.duration(s.durationMin)}',
                          color: PColors.pBlue,
                          bar: PColors.navy,
                          onTap: () => context.push('/schedules/${s.id}'),
                        ),
                      for (final t in timed)
                        _block(
                          top: y(t.startAt!) + 6,
                          left: left,
                          width: w,
                          height: ((t.durationMin ?? 30) / 60 * _hourH - 8).clamp(36, 400),
                          title: t.title,
                          subtitle: t.doneAt != null ? 'Done' : null,
                          trailing:
                              t.doneAt != null ? '' : (t.focusable ? 'Focus · ${Fmt.duration(t.durationMin ?? 45)}' : 'P${t.priority}'),
                          color: t.doneAt != null ? PColors.pGreen : PColors.priorityTint(t.priority),
                          bar: t.doneAt != null ? PColors.green : PColors.priority(t.priority),
                          onTap: () => context.push('/tasks/${t.id}'),
                        ),
                      if (day.year == now.year && day.month == now.month && day.day == now.day && now.hour >= _firstHour)
                        Positioned(
                          top: y(now) - 4,
                          left: 62,
                          right: 20,
                          child: Row(
                            children: [
                              Container(width: 8, height: 8, decoration: const BoxDecoration(color: PColors.red, shape: BoxShape.circle)),
                              Expanded(child: Container(height: 2, color: PColors.red)),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _block({
    required double top,
    required double left,
    required double width,
    required double height,
    required String title,
    String? subtitle,
    required String trailing,
    required Color color,
    required Color bar,
    required VoidCallback onTap,
  }) =>
      Positioned(
        top: top,
        left: left,
        width: width,
        height: height,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                      width: 4,
                      height: (height - 16).clamp(10, 30),
                      decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: PColors.ink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        if (subtitle != null && height > 44)
                          Text(subtitle, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.body)),
                      ],
                    ),
                  ),
                  if (trailing.isNotEmpty) Text(trailing, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.body)),
                ],
              ),
            ),
          ),
        ),
      );
}
