import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/session_machine.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/flux.dart';
import '../../data/providers.dart';
import 'session_controller.dart';

/// Floating "island" that sits just above the nav pill on every tab while a
/// focus session is live. Tap to return to the session.
class SessionMiniBar extends ConsumerWidget {
  const SessionMiniBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    if (s == null || s.phase == SessionPhase.ended) return const SizedBox.shrink();
    ref.watch(clockProvider); // tick every second
    final now = DateTime.now();
    final (mood, status, time) = switch (s.phase) {
      SessionPhase.onBreak => (FluxMood.onBreak, 'On break', Fmt.clock(s.breakRemainingSec(now))),
      SessionPhase.paused => (FluxMood.idle, 'Paused', Fmt.clock(s.remainingSec(now))),
      SessionPhase.timeUp => (FluxMood.happy, "Time's up", '0:00'),
      SessionPhase.overtime => (FluxMood.focused, 'Overtime', '+${Fmt.clock(s.overtimeSec(now))}'),
      _ => (FluxMood.focused, 'Focusing', Fmt.clock(s.remainingSec(now))),
    };
    final progress = s.plannedSec == 0 ? 0.0 : (s.focusedSec(now) / s.plannedSec).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: PSpace.s8),
      child: Semantics(
        button: true,
        label: '$status: ${s.title}, $time. Open session.',
        excludeSemantics: true,
        child: Material(
          color: PColors.navy,
          // Hairline so the island keeps its edge over the night sky / night sheet.
          shape: StadiumBorder(side: BorderSide(color: PColors.onNight.withValues(alpha: 0.16))),
          elevation: 0,
          shadowColor: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(PRadius.pill),
            onTap: () => context.go('/session'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 18, 6),
                child: Row(
                  children: [
                    FluxArt(mood: mood, width: 40),
                    const SizedBox(width: PSpace.s12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: PText.bodyStrong.copyWith(fontSize: 15, color: PColors.onNight)),
                          Text(SessionController.isResting(s.phase) ? '$status · apps unblocked' : '$status · apps blocked',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: PText.micro.copyWith(color: PColors.onNightSub)),
                        ],
                      ),
                    ),
                    const SizedBox(width: PSpace.s12),
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3,
                        color: PColors.butter,
                        backgroundColor: PColors.onNight.withValues(alpha: 0.18),
                      ),
                    ),
                    const SizedBox(width: PSpace.s12),
                    Text(time, style: PText.headline.copyWith(color: PColors.onNight, fontFeatures: const [FontFeature.tabularFigures()])),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
