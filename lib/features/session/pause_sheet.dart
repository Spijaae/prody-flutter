import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/motion.dart';
import '../../core/rules/pause_rules.dart';
import '../../core/rules/session_machine.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import 'session_controller.dart';

enum _Choice { keep, pause, break5 }

/// "Leave Flux now?": the second half of pausing (PRD 3.2). Says what pausing costs, asks
/// why, offers a break when that fits better, and keeps "Pause anyway" locked for a while.
Future<void> showPauseSheet(BuildContext context, WidgetRef ref, {required int blockedCount}) async {
  final s = ref.read(sessionProvider);
  if (s == null || s.phase != SessionPhase.running) return;
  final choice = await showPSheet<_Choice>(context, (_) => _PauseSheet(s: s, blockedCount: blockedCount));
  final c = ref.read(sessionProvider.notifier);
  switch (choice) {
    case _Choice.pause:
      await c.pause();
    case _Choice.break5:
      await c.startBreak(5);
    case _Choice.keep || null:
      break;
  }
}

class _PauseSheet extends StatefulWidget {
  const _PauseSheet({required this.s, required this.blockedCount});
  final SessionState s;
  final int blockedCount;

  @override
  State<_PauseSheet> createState() => _PauseSheetState();
}

class _PauseSheetState extends State<_PauseSheet> {
  PauseReason? _reason;
  late int _wait = PauseRules.waitSec(widget.s.pauseCount);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_wait <= 1) t.cancel();
      setState(() => _wait = (_wait - 1).clamp(0, 99));
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final now = DateTime.now();
    final nudge = _reason == null ? null : PauseRules.nudge(_reason!);
    final canPause = _reason != null && _wait == 0;
    final pauseLabel = _reason == null
        ? 'Pick a reason to pause'
        : _wait > 0
            ? 'Pause anyway in ${_wait}s'
            : 'Pause anyway';

    Widget reason(PauseReason r) => Expanded(
          child: ChoicePill(label: PauseRules.label(r), selected: _reason == r, onTap: () => setState(() => _reason = r)),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: FluxArt(mood: FluxMood.sad, width: 96)),
          const SizedBox(height: 8),
          Semantics(
            header: true,
            child: Text(PauseRules.title(s.pauseCount), style: PText.headline.copyWith(color: PColors.ink), textAlign: TextAlign.center),
          ),
          const SizedBox(height: 6),
          Text(
            PauseRules.facts(
              focusedMin: s.focusedSec(now) ~/ 60,
              percent: (s.progress(now) * 100).round(),
              blockedCount: widget.blockedCount,
              pauseCount: s.pauseCount,
            ),
            style: PText.body.copyWith(color: PColors.body),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          Text('Why do you want to stop?', style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: PColors.sub)),
          const SizedBox(height: 8),
          Row(children: [reason(PauseReason.urgent), const SizedBox(width: 8), reason(PauseReason.body)]),
          const SizedBox(height: 8),
          Row(children: [reason(PauseReason.tired), const SizedBox(width: 8), reason(PauseReason.distracted)]),
          AnimatedSize(
            duration: PMotionX.reduced(context) ? Duration.zero : PMotion.state,
            curve: PEase.out,
            child: nudge == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(nudge, style: PText.caption.copyWith(color: PColors.body), textAlign: TextAlign.center),
                        if (PauseRules.suggestsBreak(_reason!)) ...[
                          const SizedBox(height: 10),
                          SecondaryButton(label: 'Take a 5 min break instead', onPressed: () => Navigator.pop(context, _Choice.break5)),
                        ],
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(label: 'Keep focusing', onPressed: () => Navigator.pop(context, _Choice.keep)),
          const SizedBox(height: 4),
          Center(
            child: PTextButton(
              label: pauseLabel,
              color: PColors.sub,
              onPressed: canPause ? () => Navigator.pop(context, _Choice.pause) : null,
            ),
          ),
        ],
      ),
    );
  }
}
