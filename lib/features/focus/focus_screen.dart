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
import '../../data/providers.dart';
import '../session/session_controller.dart';
import 'start_focus.dart';

/// C1 Focus tab + C2 setup sheet.
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  int? _minutes;
  static const _presets = [25, 45, 60];

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final minutes = _minutes ?? settings.defaultFocusMin;
    final schedules = ref.watch(schedulesProvider).value ?? const [];
    final active = ref.watch(sessionProvider);
    final now = ref.watch(minuteProvider).value ?? DateTime.now();
    final custom = !_presets.contains(minutes);
    final lists = ref.watch(blockListsProvider).value ?? const [];
    final defList = lists.where((l) => l.list.isDefault).firstOrNull ?? lists.firstOrNull;

    // Next occurrence of each enabled schedule in the coming week.
    final upcoming = [
      for (final s in schedules.where((s) => s.enabled))
        (
          s,
          ScheduleRules.occurrences(
            weekdaysMask: s.weekdays,
            startMinuteOfDay: s.startMinuteOfDay,
            fromLocal: now,
            toLocal: now.add(const Duration(days: 8)),
            restDaysMask: settings.restDays,
          ).firstOrNull,
        ),
    ]..sort((a, b) => (a.$2 ?? DateTime(9999)).compareTo(b.$2 ?? DateTime(9999)));

    return PlanningScaffold(
      skyHeight: 380,
      sheetTop: 330,
      showSun: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenTitle('Focus'),
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.35),
                boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.6), blurRadius: 40, spreadRadius: 4)],
              ),
              alignment: Alignment.center,
              child: const FluxArt(mood: FluxMood.idle, width: 140, bob: true),
            ),
          ),
        ],
      ),
      children: [
        if (active != null) ...[
          AlertCard(
            icon: PIcons.timer,
            title: 'Focus in progress',
            subtitle: active.title,
            action: 'Open',
            onAction: () => context.go('/session'),
            color: PColors.pBlue,
            accent: PColors.navy,
          ),
          const SizedBox(height: 20),
        ],
        Semantics(header: true, child: Text('How long?', style: PText.title2.copyWith(color: PColors.ink))),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final m in _presets) ...[
              Expanded(child: ChoicePill(label: '$m min', selected: minutes == m, onTap: () => setState(() => _minutes = m))),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: ChoicePill(
                label: custom ? Fmt.durShort(minutes) : 'Custom',
                selected: custom,
                onTap: () async {
                  final v = await showPSheet<int>(context, (_) => FocusSetupSheet(initial: minutes));
                  if (v != null) setState(() => _minutes = v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Outcome preview: when it ends and what gets blocked, before committing.
        if (active == null)
          Row(
            children: [
              const PIcon(PIcons.clock, size: 16, color: PColors.sub),
              const SizedBox(width: 6),
              Text('Ends at ${Fmt.hm(now.add(Duration(minutes: minutes)))}', style: PText.caption.copyWith(color: PColors.body)),
              if (defList != null) ...[
                const SizedBox(width: 14),
                const PIcon(PIcons.shield, size: 16, color: PColors.sub),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${defList.list.name} · ${defList.count} blocked',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PText.caption.copyWith(color: PColors.body),
                  ),
                ),
              ],
            ],
          ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: active != null ? 'Back to focus' : 'Start focus',
          icon: const PlayGlyph(size: 38, color: PColors.onNight),
          onPressed: () => active != null ? context.go('/session') : startFocus(context, ref, title: 'Focus', minutes: minutes),
        ),
        const SizedBox(height: 28),
        SectionHeader(
          'Scheduled',
          trailing: PTextButton(label: 'New', onPressed: () => context.push('/schedules/new')),
        ),
        if (upcoming.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Schedule a session and Prody starts it on time, with your apps blocked.',
                style: PText.caption.copyWith(color: PColors.sub)),
          )
        else
          SizedBox(
            // 148 at default text size; the text part grows with the system text scale.
            height: 92 + MediaQuery.textScalerOf(context).scale(56),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: upcoming.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final (s, next) = upcoming[i];
                final colors = [PColors.pBlue, PColors.pTeal, PColors.pOrange, PColors.pGreen];
                final when = next == null ? 'Rest week' : '${Fmt.relDay(next, now)} · ${Fmt.hm(next)}';
                return SizedBox(
                  width: 165,
                  child: ScheduleTile(
                    title: s.name,
                    // Two deliberate lines (when / how long) instead of a random wrap mid-duration.
                    meta: '$when\n${Fmt.durShort(s.durationMin)}',
                    color: colors[i % colors.length],
                    onTap: () => context.push('/schedules/${s.id}'),
                    onPlay: active != null
                        ? null
                        : () =>
                            startFocus(context, ref, title: s.name, minutes: s.durationMin, scheduleId: s.id, blockListId: s.blockListId),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// C2: big numeral with − / + and presets. Pops the chosen minutes.
class FocusSetupSheet extends StatefulWidget {
  const FocusSetupSheet({super.key, required this.initial});
  final int initial;

  @override
  State<FocusSetupSheet> createState() => _FocusSetupSheetState();
}

class _FocusSetupSheetState extends State<FocusSetupSheet> {
  late int _m = widget.initial;

  void _step(int d) => setState(() => _m = (_m + d).clamp(5, 180));

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Focus length', style: PText.headline.copyWith(color: PColors.ink), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RoundIconButton(
                    tooltip: 'Five minutes less',
                    onPressed: _m > 5 ? () => _step(-5) : null,
                    size: 52,
                    child: Text('−', style: PText.title2.copyWith(color: PColors.navy))),
                const SizedBox(width: 20),
                SizedBox(
                  width: 150,
                  child: Column(
                    children: [
                      Text('$_m', style: PText.display.copyWith(color: PColors.ink), textAlign: TextAlign.center),
                      Text('minutes', style: PText.caption.copyWith(color: PColors.sub)),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                RoundIconButton(
                    tooltip: 'Five minutes more',
                    onPressed: _m < 180 ? () => _step(5) : null,
                    size: 52,
                    child: Text('+', style: PText.title2.copyWith(color: PColors.navy))),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                for (final p in const [15, 25, 45, 60, 90]) ...[
                  Expanded(child: ChoicePill(label: '$p', selected: _m == p, onTap: () => setState(() => _m = p))),
                  if (p != 90) const SizedBox(width: 6),
                ],
              ],
            ),
            const SizedBox(height: 24),
            PrimaryButton(label: 'Use ${Fmt.duration(_m)}', onPressed: () => Navigator.pop(context, _m)),
          ],
        ),
      );
}
