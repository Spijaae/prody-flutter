import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../platform/categories.dart';

final _blocksAllProvider = StreamProvider<List<BlockEventRow>>(
  (ref) => ref.watch(sessionsRepoProvider).watchBlocks(DateTime(2000), DateTime(2100)),
);

/// E2: Week/Month, big number + delta, bar chart, 3 inline stats, most blocked.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  bool _month = false;

  @override
  Widget build(BuildContext context) {
    final runs = ref.watch(allRunsProvider).value ?? const <SessionRunRow>[];
    final tasks = ref.watch(allTasksProvider).value ?? const <TaskRow>[];
    final blocks = ref.watch(_blocksAllProvider).value ?? const <BlockEventRow>[];
    final now = ref.watch(minuteProvider).value ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final DateTime from, to, prevFrom;
    if (_month) {
      from = DateTime(now.year, now.month);
      to = DateTime(now.year, now.month + 1);
      prevFrom = DateTime(now.year, now.month - 1);
    } else {
      from = today.subtract(Duration(days: today.weekday - 1));
      to = DateTime(from.year, from.month, from.day + 7);
      prevFrom = DateTime(from.year, from.month, from.day - 7);
    }
    bool inRange(DateTime t, DateTime a, DateTime b) => !t.isBefore(a) && t.isBefore(b);
    int minsOf(Iterable<SessionRunRow> rs) => rs.fold(0, (a, r) => a + r.focusedSec + r.overtimeSec) ~/ 60;

    final cur = runs.where((r) => inRange(r.startedAt, from, to)).toList();
    final prev = runs.where((r) => inRange(r.startedAt, prevFrom, from)).toList();
    final total = minsOf(cur);
    final delta = total - minsOf(prev);
    final days = to.difference(from).inHours ~/ 24;
    final perDay = List<int>.generate(days, (i) {
      final d = DateTime(from.year, from.month, from.day + i);
      final e = DateTime(d.year, d.month, d.day + 1);
      return minsOf(cur.where((r) => inRange(r.startedAt, d, e)));
    });
    final sessions = cur.where((r) => r.endedAt != null && r.focusedSec >= 60).length;
    final done = tasks.where((t) => t.doneAt != null && inRange(t.doneAt!, from, to)).length;
    final points = cur.fold<int>(0, (a, r) => a + r.pointsEarned);

    final blocked = <String, int>{};
    for (final b in blocks.where((b) => inRange(b.at, from, to))) {
      final key = categoryByKey(b.category)?.label ?? b.targetLabel;
      blocked[key] = (blocked[key] ?? 0) + 1;
    }
    final top = blocked.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return PlanningScaffold(
      skyHeight: 230,
      sheetTop: 150,
      showSun: false,
      header: ScreenTitle(
        'Insights',
        trailing: SegmentedToggle<bool>(
          values: const [false, true],
          selected: _month,
          labelOf: (v) => v ? 'Month' : 'Week',
          onChanged: (v) => setState(() => _month = v),
        ),
      ),
      children: [
        Text(_month ? Fmt.month(from) : 'This week', style: PText.caption.copyWith(color: PColors.sub)),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(Fmt.total(total), style: PText.display.copyWith(fontSize: 56, height: 1.1, color: PColors.ink)),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                delta == 0 ? 'same as last ${_month ? 'month' : 'week'}' : '${delta > 0 ? '+' : '−'}${Fmt.total(delta.abs())} vs last ${_month ? 'month' : 'week'}',
                style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: delta >= 0 ? PColors.green : PColors.sub),
              ),
            ),
          ],
        ),
        Text('focused', style: PText.body.copyWith(color: PColors.body)),
        const SizedBox(height: 20),
        _Bars(values: perDay, from: from, today: today, month: _month),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            InlineStat(value: '$sessions', label: 'sessions'),
            InlineStat(value: '$done', label: 'tasks done', color: PColors.green),
            InlineStat(value: '$points', label: 'points', color: PColors.navy),
          ],
        ),
        const SizedBox(height: 28),
        const SectionHeader('Most blocked'),
        if (top.isEmpty)
          Text('Nothing blocked yet. Blocks show up here once a session stops an app.', style: PText.caption.copyWith(color: PColors.sub))
        else
          PCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                for (final e in top.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(child: Text(e.key, style: PText.body.copyWith(color: PColors.ink))),
                        Text('${e.value}×', style: PText.bodyStrong.copyWith(color: PColors.navy)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.values, required this.from, required this.today, required this.month});
  final List<int> values;
  final DateTime from;
  final DateTime today;
  final bool month;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<int>(0, (a, b) => b > a ? b : a);
    return Semantics(
      label: 'Focus minutes per day: ${values.join(', ')}',
      excludeSemantics: true,
      child: SizedBox(
        height: 160,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: month ? 1.5 : 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: max == 0 ? 0.02 : (values[i] / max).clamp(0.02, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: DateTime(from.year, from.month, from.day + i) == today ? PColors.navy : PColors.pBlue,
                              borderRadius: BorderRadius.circular(month ? 3 : 8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 15,
                        child: Text(
                          month ? ((i + 1) % 5 == 0 || i == 0 ? '${i + 1}' : '') : Fmt.weekdayLetters[i],
                          style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
