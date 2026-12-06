import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/flux.dart';
import '../../core/theme/phase.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/sky.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../data/repos.dart';
import '../../core/motion/motion.dart';

final _runProvider = FutureProvider.autoDispose.family<SessionRunRow?, String>((ref, id) => ref.read(sessionsRepoProvider).getRun(id));
final _blocksProvider = FutureProvider.autoDispose.family<int, String>((ref, id) => ref.read(sessionsRepoProvider).blocksForRun(id));

/// C6: big minutes, inline stats, Flux progress, mark done, mood.
class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key, required this.runId});
  final String runId;

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  int? _mood;

  Future<void> _setMood(int m) async {
    setState(() => _mood = m);
    await ref.read(sessionsRepoProvider).updateRun(widget.runId, SessionRunsCompanion(mood: Value(m)));
  }

  void _continue(List<SessionRunRow> runs) {
    final before = SessionsRepo.totalsOf(runs.where((r) => r.id != widget.runId).toList());
    final after = SessionsRepo.totalsOf(runs);
    final grew = FluxRules.grew(
      beforeMin: before.totalMin,
      hadCompletedBefore: before.hasCompleted,
      afterMin: after.totalMin,
      hasCompletedAfter: after.hasCompleted,
    );
    context.go(grew ? '/session/grew' : '/today');
  }

  @override
  Widget build(BuildContext context) {
    final run = ref.watch(_runProvider(widget.runId));
    final runs = ref.watch(allRunsProvider).value ?? const <SessionRunRow>[];
    final flux = ref.watch(fluxProvider);
    return Scaffold(
      body: SkyBackground(
        phase: SkyPhase.sunset,
        stars: false,
        child: SafeArea(
          child: PhoneColumn(
            child: run.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text("Couldn't load this session: $e")),
              data: (r) {
                if (r == null) {
                  return Center(child: PTextButton(label: 'Back to Today', onPressed: () => context.go('/today')));
                }
                final mins = (r.focusedSec + r.overtimeSec) ~/ 60;
                final blocks = ref.watch(_blocksProvider(r.id)).value ?? 0;
                final task = r.taskId == null ? null : ref.watch(taskProvider(r.taskId!)).value;
                final early = r.endReason == 'emergencyEnd' || r.endReason == 'stoppedEarly';
                return ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  children: _stagger([
                    Center(child: FluxArt(mood: early ? FluxMood.comforting : FluxMood.happy, width: 150, bob: true)),
                    const SizedBox(height: 8),
                    Text(early ? 'Every minute counts.' : 'Nice focus.',
                        style: PText.flux.copyWith(color: PColors.ink), textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Semantics(
                      label: '$mins minutes focused',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          // Same face as the live timer, so the result reads as the session's number.
                          CountUp(
                            value: mins,
                            builder: (_, v) =>
                                Text('$v', style: PText.timer.copyWith(fontSize: 88, color: PColors.ink), textAlign: TextAlign.center),
                          ),
                          const SizedBox(height: 4),
                          Text('minutes focused${r.overtimeSec > 59 ? ' · ${r.overtimeSec ~/ 60} overtime' : ''}',
                              style: PText.body.copyWith(color: PColors.body), textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(r.title, style: PText.caption.copyWith(color: PColors.sub), textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    // One quiet card, equal columns, hairline dividers. Steps only when the
                    // session had a task (otherwise "0 steps" is noise).
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration:
                          BoxDecoration(color: PColors.card.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(PRadius.r24)),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Expanded(
                              child: CountUp(value: r.pointsEarned, builder: (_, v) => _SumStat(value: '+$v', label: 'points')),
                            ),
                            const VerticalDivider(width: 1, thickness: 1, color: PColors.line),
                            Expanded(child: _SumStat(value: '$blocks', label: blocks == 1 ? 'block' : 'blocks')),
                            if (task != null || r.stepsDone > 0) ...[
                              const VerticalDivider(width: 1, thickness: 1, color: PColors.line),
                              Expanded(child: _SumStat(value: '${r.stepsDone}', label: r.stepsDone == 1 ? 'step done' : 'steps done')),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration:
                          BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(PRadius.r24)),
                      child: Row(
                        children: [
                          FluxArt(stage: flux.stage, width: 56),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Flux · ${flux.stage.label}', style: PText.bodyStrong.copyWith(color: PColors.ink)),
                                const SizedBox(height: 6),
                                ThinProgress(value: flux.progress),
                                const SizedBox(height: 6),
                                Text(
                                  flux.next == null
                                      ? 'Fully grown. Flux never shrinks.'
                                      : flux.minutesToNext == null
                                          ? 'Finish a 5-minute session to hatch.'
                                          : '${Fmt.total(flux.minutesToNext!)} to ${flux.next!.label}',
                                  style: PText.micro.copyWith(color: PColors.sub),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (task != null) ...[
                      const SizedBox(height: 12),
                      CheckboxListTile(
                        value: task.task.doneAt != null,
                        onChanged: (v) => ref.read(tasksRepoProvider).setDone(task.task.id, v ?? false),
                        title: Text('Mark "${task.task.title}" done', style: PText.bodyStrong.copyWith(color: PColors.ink)),
                        controlAffinity: ListTileControlAffinity.leading,
                        tileColor: Colors.white.withValues(alpha: 0.7),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PRadius.r16)),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text('How did it feel?', style: PText.bodyStrong.copyWith(color: PColors.ink), textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final (i, label) in const [(1, 'Hard'), (2, 'Okay'), (3, 'Great')]) ...[
                          Expanded(child: ChoicePill(label: label, selected: (_mood ?? r.mood) == i, onTap: () => _setMood(i))),
                          if (i != 3) const SizedBox(width: 8),
                        ],
                      ],
                    ),
                    const SizedBox(height: 28),
                    PrimaryButton(label: 'Done', onPressed: () => _continue(runs)),
                  ]),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Summary items enter one after another (gsap stagger), spacers excluded.
List<Widget> _stagger(List<Widget> items) {
  var i = 0;
  return [
    for (final w in items)
      if (w is SizedBox && w.child == null) w else Reveal(delay: PMotionX.staggerAt(i++), child: w)
  ];
}

class _SumStat extends StatelessWidget {
  const _SumStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(value, style: PText.title2.copyWith(fontSize: 22, fontWeight: FontWeight.w900, color: PColors.navy)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub)),
        ],
      );
}

/// C7: confetti dots, new stage, next-stage bar.
class FluxGrewScreen extends ConsumerWidget {
  const FluxGrewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flux = ref.watch(fluxProvider);
    return Scaffold(
      body: SkyBackground(
        phase: SkyPhase.sunset,
        stars: false,
        child: SafeArea(
          child: PhoneColumn(
            child: Stack(
              children: [
                const Positioned.fill(child: IgnorePointer(child: _Confetti())),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Spacer(),
                      // Flux pops to its new size (back.out), then the text follows.
                      Flexible(
                        child: Reveal(
                          scale: 0.6,
                          dy: 0,
                          duration: const Duration(milliseconds: 700),
                          child: FittedBox(child: FluxArt(stage: flux.stage, width: 240, bob: true)),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        header: true,
                        child: Text('Flux grew!', style: PText.title1.copyWith(color: PColors.ink), textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Stage ${flux.stage.number} of ${FluxRules.stageCount} · ${flux.stage.label}',
                        style: PText.body.copyWith(color: PColors.body),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      if (flux.next != null) ...[
                        ThinProgress(value: flux.progress),
                        const SizedBox(height: 8),
                        Text(
                          flux.minutesToNext == null ? '' : '${Fmt.total(flux.minutesToNext!)} of focus to ${flux.next!.label}',
                          style: PText.caption.copyWith(color: PColors.sub),
                        ),
                      ] else
                        Text('Fully grown. Flux never shrinks.', style: PText.caption.copyWith(color: PColors.sub)),
                      const Spacer(),
                      PrimaryButton(label: 'Continue', onPressed: () => context.go('/today')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dots drift down into place and fade in once (power2.out), then stay still.
class _Confetti extends StatelessWidget {
  const _Confetti();
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: PMotionX.reduced(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 1400),
        curve: PEase.out,
        builder: (_, t, __) => CustomPaint(painter: _ConfettiPainter(t)),
      );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);

  /// 0 → 1 entrance progress.
  final double t;
  static const _colors = [PColors.navy, PColors.orange, PColors.green, PColors.yellow, PColors.blue, PColors.red];
  @override
  void paint(Canvas canvas, Size s) {
    final r = math.Random(3);
    for (var i = 0; i < 36; i++) {
      // Keep dots to the top band and the side margins, so they never sit on Flux or the text.
      final top = i < 20;
      final x = top ? r.nextDouble() * s.width : (i.isEven ? r.nextDouble() * 0.14 : 0.86 + r.nextDouble() * 0.14) * s.width;
      final y = top ? r.nextDouble() * s.height * 0.16 : s.height * (0.16 + r.nextDouble() * 0.34);
      // Each dot falls ~60px with a small per-dot lag.
      final lag = (i % 6) * 0.06;
      final k = ((t - lag) / (1 - lag)).clamp(0.0, 1.0);
      final p = Offset(x, y - 60 * (1 - k));
      canvas.drawCircle(p, 2.5 + r.nextDouble() * 3, Paint()..color = _colors[i % _colors.length].withValues(alpha: 0.8 * k));
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
