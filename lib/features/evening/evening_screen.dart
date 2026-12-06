import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/phase.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/sky.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../core/rules/tomorrow_planner.dart';
import 'tomorrow_service.dart';

/// E1: focused time, tasks done, suggestions for tomorrow (ticked ones are planned on wrap-up),
/// optional line, "Wrap up the day".
class EveningScreen extends ConsumerStatefulWidget {
  const EveningScreen({super.key});

  @override
  ConsumerState<EveningScreen> createState() => _EveningScreenState();
}

class _EveningScreenState extends ConsumerState<EveningScreen> {
  final _note = TextEditingController();
  Set<int>? _picked;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final runs = ref.watch(allRunsProvider).value ?? const <SessionRunRow>[];
    final tasks = ref.watch(todayTasksProvider).value ?? const <TaskRow>[];
    final mins = runs
            .where((r) => !r.startedAt.isBefore(today) && r.startedAt.isBefore(tomorrow))
            .fold<int>(0, (a, r) => a + r.focusedSec + r.overtimeSec) ~/
        60;
    final done = tasks.where((t) => t.doneAt != null).length;
    final plan = ref.watch(tomorrowPlanProvider).value;
    // Ticks start from the planner's picks and are the user's from then on.
    if (plan != null && _picked == null) {
      _picked = {for (var i = 0; i < plan.items.length; i++) if (plan.items[i].selected) i};
    }
    final picks = plan == null ? const <Suggestion>[] : [for (final i in _picked ?? const <int>{}) plan.items[i]];

    return Scaffold(
      body: SkyBackground(
        phase: SkyPhase.night,
        clouds: false,
        child: SafeArea(
          child: PhoneColumn(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: RoundIconButton(
                    tooltip: 'Back',
                    night: true,
                    size: 44,
                    onPressed: () => context.canPop() ? context.pop() : context.go('/today'),
                    child: const PIcon(PIcons.chevL, size: 20, color: PColors.onNight),
                  ),
                ),
                const SizedBox(height: 8),
                const Center(child: FluxArt(mood: FluxMood.sleepy, width: 150, bob: true)),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text('How did today go?',
                      style: PText.title1.copyWith(fontSize: 28, color: PColors.onNight), textAlign: TextAlign.center),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    InlineStat(value: Fmt.total(mins), label: 'focused', color: PColors.onNight, night: true),
                    InlineStat(value: '$done', label: 'tasks done', color: PColors.onNight, night: true),
                  ],
                ),
                const SizedBox(height: 24),
                _ForTomorrow(picked: _picked, onToggle: (i) => setState(() => _picked!.contains(i) ? _picked!.remove(i) : _picked!.add(i))),
                const SizedBox(height: 16),
                TextField(
                  controller: _note,
                  maxLines: 2,
                  style: PText.body.copyWith(color: PColors.onNight),
                  decoration: InputDecoration(
                    labelText: 'One line about today (optional)',
                    labelStyle: PText.body.copyWith(color: PColors.onNightSub),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                const SizedBox(height: 24),
                PrimaryButton.onNight(
                  label: picks.isEmpty ? 'Wrap up the day' : 'Wrap up · plan ${picks.length} for tomorrow',
                  onPressed: () async {
                    await applyTomorrowPlan(ref.read(tasksRepoProvider), picks, now);
                    await ref.read(sessionsRepoProvider).wrapDay(today, _note.text.trim().isEmpty ? null : _note.text.trim());
                    if (context.mounted) context.go('/today');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "For tomorrow": the planner's suggestions with a tick each. Calm: one line of why per row.
class _ForTomorrow extends ConsumerWidget {
  const _ForTomorrow({required this.picked, required this.onToggle});
  final Set<int>? picked;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(tomorrowPlanProvider).value;
    if (plan == null) return const SizedBox(height: 8);
    final picks = [for (final i in picked ?? const <int>{}) plan.items[i]];
    final planned = plan.plannedMin(picks);
    final load = plan.restDay
        ? 'Tomorrow is a rest day, so nothing is ticked.'
        : picks.isEmpty
            ? 'Tick what you want on tomorrow\'s list.'
            : plan.usualFocusMin > 0
                ? 'About ${Fmt.total(planned)} ticked · you usually focus ${Fmt.total(plan.usualFocusMin)}'
                : 'About ${Fmt.total(planned)} ticked';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('For tomorrow', style: PText.headline.copyWith(color: PColors.onNight))),
        const SizedBox(height: 4),
        Text(
          plan.items.isEmpty ? 'Nothing to carry over. Tomorrow starts clean.' : load,
          style: PText.caption.copyWith(color: PColors.onNightSub),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < plan.items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Reveal(
              delay: PMotionX.staggerAt(i),
              child: _SuggestionRow(s: plan.items[i], on: picked?.contains(i) ?? false, onTap: () => onToggle(i)),
            ),
          ),
      ],
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.s, required this.on, required this.onTap});
  final Suggestion s;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: on,
        button: true,
        label: '${s.title}. ${s.reason}',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Glass(
            night: true,
            radius: 16,
            shadow: false,
            padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
            child: Row(
              children: [
                SizedBox(
                  width: PSpace.minTap,
                  height: PSpace.minTap,
                  child: Center(
                    child: AnimatedContainer(
                      duration: PMotionX.reduced(context) ? Duration.zero : PMotion.state,
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: on ? PColors.onNight : Colors.transparent,
                        border: Border.all(color: on ? PColors.onNight : PColors.onNightSub, width: 2),
                      ),
                      child: on ? const Icon(Icons.check_rounded, size: 16, color: PColors.navy) : null,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: PText.body.copyWith(color: PColors.onNight)),
                      const SizedBox(height: 2),
                      Text(s.reason, maxLines: 2, overflow: TextOverflow.ellipsis, style: PText.caption.copyWith(color: PColors.onNightSub)),
                    ],
                  ),
                ),
                if (s.durationMin != null) ...[
                  const SizedBox(width: 8),
                  Text(Fmt.durShort(s.durationMin!), style: PText.caption.copyWith(color: PColors.onNightSub)),
                ],
              ],
            ),
          ),
        ),
      );
}
