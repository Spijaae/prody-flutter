import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../platform/categories.dart';
import '../../core/motion/motion.dart';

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

    final blocked = <String, int>{};
    for (final b in blocks.where((b) => inRange(b.at, from, to))) {
      final key = categoryByKey(b.category)?.label ?? b.targetLabel;
      blocked[key] = (blocked[key] ?? 0) + 1;
    }
    final top = blocked.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    // Peak hours: the 2-hour window (by session start) with the most focus.
    final byHour = List<int>.filled(24, 0);
    for (final r in cur) {
      byHour[r.startedAt.hour] += (r.focusedSec + r.overtimeSec) ~/ 60;
    }
    String? peak;
    var best = 0;
    for (var h = 0; h < 23; h++) {
      final v = byHour[h] + byHour[h + 1];
      if (v > best) {
        best = v;
        peak = '${h.toString().padLeft(2, '0')}–${(h + 2).toString().padLeft(2, '0')}';
      }
    }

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
        // Figma E2: big total, "focused …" and the green delta pill on one wrapping line.
        Text(Fmt.total(total), style: PText.title1.copyWith(fontSize: 46, height: 1.0, letterSpacing: -0.46, color: PColors.ink)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(_month ? 'focused in ${Fmt.month(from)}' : 'focused this week',
                style: PText.body.copyWith(fontSize: 15, color: PColors.body)),
            if (total > 0 || delta != 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration:
                    BoxDecoration(color: delta >= 0 ? PColors.pGreen : PColors.priorityTint(4), borderRadius: BorderRadius.circular(14)),
                child: Text(
                  delta == 0
                      ? 'Same as last ${_month ? 'month' : 'week'}'
                      : '${delta > 0 ? '+' : '−'}${Fmt.total(delta.abs())} vs last ${_month ? 'month' : 'week'}',
                  style: PText.caption.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: delta >= 0 ? PColors.green : PColors.sub),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        PCard(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          child: _Bars(values: perDay, from: from, today: today, month: _month),
        ),
        const SizedBox(height: 20),
        IntrinsicHeight(
          child: Row(
            children: [
              Expanded(child: _Stat(value: '$sessions', label: 'sessions')),
              const VerticalDivider(width: 1, thickness: 1, color: PColors.line),
              Expanded(child: _Stat(value: '$done', label: 'tasks done', padLeft: true)),
              const VerticalDivider(width: 1, thickness: 1, color: PColors.line),
              Expanded(child: _Stat(value: peak ?? '—', label: 'peak hours', padLeft: true)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _MostBlocked(top: top),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.padLeft = false});
  final String value;
  final String label;
  final bool padLeft;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(left: padLeft ? 16 : 0, right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, maxLines: 1, style: PText.title2.copyWith(fontSize: 22, fontWeight: FontWeight.w900, color: PColors.ink)),
            ),
            const SizedBox(height: 2),
            Text(label, maxLines: 2, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub)),
          ],
        ),
      );
}

/// Figma 3541:3959: pastel card, white icon tile, "<x> blocked N times".
class _MostBlocked extends StatelessWidget {
  const _MostBlocked({required this.top});
  final List<MapEntry<String, int>> top;

  @override
  Widget build(BuildContext context) {
    final first = top.isEmpty ? null : top.first;
    final others = top.skip(1).take(3).map((e) => '${e.key} ${e.value}×').join(' · ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: PColors.pBlue, borderRadius: BorderRadius.circular(PRadius.r24)),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: PColors.card, borderRadius: BorderRadius.circular(14)),
            child: const PIcon(PIcons.shield, size: 22, color: PColors.navy),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  first == null ? 'Nothing blocked yet' : '${first.key} blocked ${first.value} ${first.value == 1 ? 'time' : 'times'}',
                  style: PText.bodyStrong.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: PColors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  first == null
                      ? 'Blocks show up here once a session stops an app.'
                      : (others.isEmpty ? 'Most blocked in this period' : 'Also $others'),
                  style: PText.caption.copyWith(fontSize: 13, color: PColors.body),
                ),
              ],
            ),
          ),
        ],
      ),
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
        height: 180,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++) Expanded(child: _bar(context, i, max)),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, int i, int max) {
    final reduced = PMotionX.reduced(context);
    final isToday = DateTime(from.year, from.month, from.day + i) == today;
    final frac = max == 0 ? 0.03 : (values[i] / max).clamp(0.03, 1.0);
    final label = month ? ((i + 1) % 5 == 0 || i == 0 ? '${i + 1}' : '') : Fmt.weekdayLetters[i];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: month ? 1.5 : 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Value label above today's bar (Figma E2), kept outside the bar's height budget.
          if (isToday && !month && values[i] > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child:
                    Text(Fmt.total(values[i]), maxLines: 1, style: PText.micro.copyWith(fontWeight: FontWeight.w700, color: PColors.navy)),
              ),
            ),
          Flexible(
            // Bars grow from the baseline left to right (stagger 45 ms, power2.out).
            child: TweenAnimationBuilder<double>(
              key: ValueKey('${month}_$i'),
              tween: Tween(begin: reduced ? frac : 0, end: frac),
              duration: Duration(milliseconds: 700 + 45 * (month ? 0 : i)),
              curve: Interval((month ? 0 : 45 * i) / (700 + 45 * (month ? 0 : i)), 1, curve: PEase.out),
              builder: (_, f, child) => FractionallySizedBox(heightFactor: f, child: child),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: month ? double.infinity : 28),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isToday ? PColors.navy : PColors.pBlue,
                      borderRadius: BorderRadius.circular(month ? 3 : (isToday ? 999 : 10)),
                      boxShadow: isToday && !month
                          ? const [BoxShadow(color: PColors.barGlow, blurRadius: 8, spreadRadius: -2, offset: Offset(0, 2))]
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 16,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: PText.micro.copyWith(
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                  color: isToday ? PColors.navy : PColors.sub,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
