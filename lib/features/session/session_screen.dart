import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/emergency.dart';
import '../../core/rules/pause_rules.dart';
import '../../core/rules/session_machine.dart';
import '../../core/theme/phase.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/sky.dart';
import '../../data/providers.dart';
import '../../platform/app_blocker.dart';
import 'pause_sheet.dart';
import 'session_controller.dart';
import '../../core/motion/motion.dart';

/// Number of apps/categories in the active block list, plus whether the OS lets us block.
final _blockInfoProvider = FutureProvider.autoDispose<({int count, BlockerStatus status})>((ref) async {
  final list = await ref.read(blockListsRepoProvider).getDefault();
  BlockerStatus status;
  try {
    status = await ref.read(appBlockerProvider).status();
  } catch (_) {
    status = BlockerStatus.notSupported;
  }
  return (count: list?.targets.length ?? 0, status: status);
});

/// C3 running, C4 break, C5 time's up, D5 emergency exit. Full-screen, no nav pill.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, this.openExit = false});

  /// Opens the emergency exit sheet right away (from the shield's "I really need it").
  final bool openExit;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  String? _lastRunId;

  // Coming back from Android settings (Accessibility switched on): refresh the "Blocked" chip.
  late final _lifecycle = AppLifecycleListener(onResume: () => ref.invalidate(_blockInfoProvider));

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _lifecycle;
    if (widget.openExit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(sessionProvider) != null) showEmergencyExit(context, ref);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SessionState?>(sessionProvider, (prev, next) {
      if (next != null) _lastRunId = next.runId;
      if (next == null && prev != null) {
        context.go('/session/summary/${prev.runId}');
      }
    });
    final s = ref.watch(sessionProvider);
    ref.watch(clockProvider); // repaint every second
    if (s == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF16307A),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('No focus running.', style: PText.body.copyWith(color: PColors.onNight)),
              const SizedBox(height: 12),
              SecondaryButton(
                label: _lastRunId != null ? 'See summary' : 'Back to Focus',
                night: true,
                onPressed: () => _lastRunId != null ? context.go('/session/summary/$_lastRunId') : context.go('/focus'),
              ),
            ],
          ),
        ),
      );
    }
    final now = DateTime.now();
    final onBreak = s.phase == SessionPhase.onBreak;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/today');
      },
      child: Scaffold(
        body: SkyBackground(
          phase: onBreak ? SkyPhase.twilight : SkyPhase.night,
          clouds: true, // C3: faint night clouds along the bottom (22 % / 18 %)
          stars: !onBreak,
          child: SafeArea(
            child: PhoneColumn(
              child: Stack(
                children: [
                  // Focus <-> break cross-fade with a slight zoom (gsap timeline: out then in).
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: PMotionX.reduced(context) ? Duration.zero : PMotion.phase,
                      switchInCurve: PEase.out,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(a), child: c),
                      ),
                      child: onBreak
                          ? _BreakView(key: const ValueKey('break'), s: s, now: now)
                          : _RunningView(key: const ValueKey('run'), s: s, now: now),
                    ),
                  ),
                  // Time's up panel rises from the bottom.
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: PMotionX.reduced(context) ? Duration.zero : PMotion.sheet,
                      switchInCurve: PEase.outStrong,
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: c),
                      ),
                      child: s.phase == SessionPhase.timeUp ? _TimeUpPanel(s: s, now: now) : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.s, required this.subtitle});
  final SessionState s;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Figma C3: title and step left-aligned, one round "more" button on the right.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title,
                      style: PText.headline.copyWith(fontSize: 17, color: PColors.onNight), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(subtitle!,
                        style: PText.caption.copyWith(fontSize: 13, color: PColors.onNightSub),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              tooltip: 'More',
              color: PColors.card,
              onSelected: (v) async {
                final c = ref.read(sessionProvider.notifier);
                switch (v) {
                  case 'today':
                    if (context.mounted) context.go('/today');
                  case 'break5':
                    await c.startBreak(5);
                  case 'break10':
                    await c.startBreak(10);
                  case 'break15':
                    await c.startBreak(15);
                  case 'exit':
                    if (context.mounted) await showEmergencyExit(context, ref);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'today', child: Text('Back to Today (focus keeps running)')),
                if (s.phase == SessionPhase.running || s.phase == SessionPhase.paused) ...[
                  const PopupMenuItem(value: 'break5', child: Text('Take a 5 min break')),
                  const PopupMenuItem(value: 'break10', child: Text('Take a 10 min break')),
                  const PopupMenuItem(value: 'break15', child: Text('Take a 15 min break')),
                ],
                const PopupMenuItem(value: 'exit', child: Text('Emergency exit')),
              ],
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const PIcon(PIcons.more, size: 20, color: PColors.onNight),
              ),
            ),
          ],
        ),
      );
}

String? _stepLine(WidgetRef ref, SessionState s) {
  if (s.taskId == null) return s.note;
  final t = ref.watch(taskProvider(s.taskId!)).value;
  if (t == null || t.steps.isEmpty) return s.note;
  final cur = t.currentStep;
  final idx = cur == null ? t.steps.length : t.steps.indexOf(cur) + 1;
  return 'Step $idx of ${t.steps.length}${cur != null ? ' · ${cur.title}' : ''}';
}

class _RunningView extends ConsumerWidget {
  const _RunningView({super.key, required this.s, required this.now});
  final SessionState s;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(sessionProvider.notifier);
    final overtime = s.phase == SessionPhase.overtime || (s.phase == SessionPhase.timeUp && s.overtimeTargetSec > 0);
    final paused = s.phase == SessionPhase.paused;
    final remaining = s.remainingSec(now);
    final ot = s.overtimeSec(now);
    final big = overtime ? '+${Fmt.clock(ot)}' : Fmt.clock(remaining);
    final sub = overtime
        ? 'Overtime · 1.5× points · ${Fmt.durShort(s.overtimeTargetSec ~/ 60)} max'
        : 'of ${Fmt.duration(s.plannedSec ~/ 60)} · ends ${Fmt.hm(s.endsAt(now))}';
    final progress = overtime ? (s.overtimeTargetSec == 0 ? 1.0 : ot / s.overtimeTargetSec) : s.progress(now);

    return Column(
      children: [
        _TopBar(s: s, subtitle: _stepLine(ref, s)),
        const Spacer(),
        // The ring glides between the once-a-second updates instead of stepping.
        TweenAnimationBuilder<double>(
          tween: Tween(end: progress),
          duration: PMotionX.reduced(context) ? Duration.zero : const Duration(seconds: 1),
          builder: (context, p, child) => ProgressRing(progress: p, color: overtime ? PColors.moon : PColors.onNight, child: child!),
          // Flux dims/brightens smoothly on pause and resume.
          child: AnimatedOpacity(
            opacity: paused ? 0.55 : 1,
            duration: PMotionX.reduced(context) ? Duration.zero : PMotion.phase,
            child: FluxArt(mood: paused ? FluxMood.sleepy : FluxMood.focused, width: 200, bob: !paused),
          ),
        ),
        const SizedBox(height: 24),
        Semantics(
          liveRegion: false,
          label: overtime ? 'Overtime ${Fmt.clock(ot)}' : '${Fmt.clock(remaining)} left',
          excludeSemantics: true,
          child: Text(big, style: PText.timer.copyWith(color: PColors.onNight)),
        ),
        const SizedBox(height: 4),
        Text(
            paused && s.pausedAt != null
                ? 'Paused for ${Fmt.clock(now.difference(s.pausedAt!).inSeconds)} · Flux is waiting'
                : sub,
            style: PText.body.copyWith(color: PColors.onNightSub), textAlign: TextAlign.center),
        const SizedBox(height: 18),
        _BlockedChip(s: s, now: now),
        const Spacer(),
        if (paused)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: PrimaryButton.onNight(label: 'Resume focus', onPressed: c.resume),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 28),
            child: _HoldToPause(
              hold: PauseRules.hold(s.pauseCount),
              enabled: s.phase == SessionPhase.running,
              onHeld: () => showPauseSheet(context, ref, blockedCount: ref.read(_blockInfoProvider).value?.count ?? 0),
            ),
          ),
      ],
    );
  }
}

class _BlockedChip extends ConsumerWidget {
  const _BlockedChip({required this.s, required this.now});
  final SessionState s;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(_blockInfoProvider).value;
    String label;
    PIcons icon = PIcons.lock;
    VoidCallback? onTap;
    if (s.emergencyUntil != null && now.isBefore(s.emergencyUntil!)) {
      label = 'Unblocked · back in ${Fmt.clock(s.emergencyUntil!.difference(now).inSeconds)}';
      icon = PIcons.shield;
    } else if (info == null) {
      label = 'Blocking…';
    } else if (info.status == BlockerStatus.notSupported) {
      label = 'Timer only on this device';
      icon = PIcons.timer;
    } else if (info.status != BlockerStatus.ready) {
      label = info.status == BlockerStatus.stopped ? 'Blocking stopped · Turn off and on' : 'Blocking is off · Fix';
      icon = PIcons.shield;
      onTap = () async {
        await ref.read(appBlockerProvider).requestPermission();
        ref.invalidate(_blockInfoProvider);
      };
    } else if (info.count == 0) {
      label = 'No apps in your block list';
      onTap = () async {
        final list = await ref.read(blockListsRepoProvider).ensureDefault();
        if (context.mounted) unawaited(context.push('/blocklists/$list'));
      };
    } else {
      label = '${s.blockListName ?? 'Block list'} · ${info.count} blocked';
    }
    return Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Glass(
          night: true,
          radius: 22,
          shadow: false,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PIcon(icon, size: 16, color: PColors.onNight),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(label,
                      style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: PColors.onNight), overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 72 px circle: press and hold to ask for a pause (PRD 3.2). The hold is long (3 s, longer
/// after each pause) and only opens the "Leave Flux now?" sheet; it never pauses by itself.
class _HoldToPause extends StatefulWidget {
  const _HoldToPause({required this.onHeld, required this.enabled, required this.hold});
  final Future<void> Function() onHeld;
  final bool enabled;
  final Duration hold;

  @override
  State<_HoldToPause> createState() => _HoldToPauseState();
}

class _HoldToPauseState extends State<_HoldToPause> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.hold)
    ..addListener(_tick)
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed) {
        HapticFeedback.heavyImpact();
        _c.reset();
        widget.onHeld();
      }
    });
  String _caption = PauseRules.holdCaption(0);

  // A small tick each time the caption changes, so the hold feels heavier as it goes.
  void _tick() {
    final next = PauseRules.holdCaption(_c.value);
    if (next != _caption) {
      if (_c.status == AnimationStatus.forward) HapticFeedback.selectionClick();
      setState(() => _caption = next);
    }
  }

  @override
  void didUpdateWidget(_HoldToPause old) {
    super.didUpdateWidget(old);
    if (old.hold != widget.hold) _c.duration = widget.hold;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _down() {
    if (widget.enabled) _c.forward();
  }

  void _up() {
    // Letting go drains the ring quickly, so a second try starts over.
    if (_c.status != AnimationStatus.completed) _c.animateBack(0, duration: const Duration(milliseconds: 250));
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Semantics(
            button: true,
            label: 'Hold to pause',
            onLongPress: widget.enabled ? widget.onHeld : null,
            excludeSemantics: true,
            child: Tooltip(
              message: 'Press and hold to pause',
              child: Listener(
                onPointerDown: (_) => _down(),
                onPointerUp: (_) => _up(),
                onPointerCancel: (_) => _up(),
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => SizedBox(
                    width: 80,
                    height: 80,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 80,
                          height: 80,
                          child: CircularProgressIndicator(
                              value: _c.value, strokeWidth: 3, color: PColors.onNight, backgroundColor: Colors.transparent),
                        ),
                        Container(
                          width: 72 - 6 * _c.value,
                          height: 72 - 6 * _c.value,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.16 + 0.1 * _c.value),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                          ),
                          alignment: Alignment.center,
                          child: const PIcon(PIcons.pause, size: 26, color: PColors.onNight),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(_caption, style: PText.caption.copyWith(color: PColors.onNightSub)),
        ],
      );
}

/// C4: Flux with mug, break countdown. Apps are unblocked until the break ends.
class _BreakView extends ConsumerWidget {
  const _BreakView({super.key, required this.s, required this.now});
  final SessionState s;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = s.breakRemainingSec(now);
    return Column(
      children: [
        _TopBar(s: s, subtitle: 'Break'),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Flexible + FittedBox: Flux shrinks instead of overflowing on short screens / big text.
              const Flexible(child: FittedBox(child: FluxArt(mood: FluxMood.onBreak, width: 220, bob: true))),
              const SizedBox(height: 20),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: FluxBubble('Stretch, sip some water. Your apps are free until the break ends.', night: true),
              ),
              const SizedBox(height: 20),
              FittedBox(child: Text(Fmt.clock(left), style: PText.timer.copyWith(fontSize: 64, color: PColors.onNight))),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'break left · ${Fmt.duration(s.focusedSec(now) ~/ 60)} focused so far',
                  textAlign: TextAlign.center,
                  // Full white: the twilight sky is lighter than night, 72% white was too faint.
                  style: PText.body.copyWith(color: PColors.onNight),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Glass(
                  night: true,
                  radius: 22,
                  shadow: false,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PIcon(PIcons.shield, size: 16, color: PColors.onNight),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Apps unblocked · back after the break',
                          style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: PColors.onNight),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: SecondaryButton(label: 'End break early', night: true, onPressed: ref.read(sessionProvider.notifier).endBreak),
        ),
      ],
    );
  }
}

/// C5: Wrap up / Keep going (overtime 1.5×, cap 60 min).
class _TimeUpPanel extends ConsumerWidget {
  const _TimeUpPanel({required this.s, required this.now});
  final SessionState s;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(sessionProvider.notifier);
    final otLeft = (SessionState.overtimeCapSec - s.overtimeTargetSec) ~/ 60;
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.35),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(color: PColors.card, borderRadius: BorderRadius.vertical(top: Radius.circular(PRadius.r32))),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: PColors.line, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 12),
              const FluxArt(mood: FluxMood.celebrating, width: 130),
              const SizedBox(height: 8),
              Semantics(header: true, child: Text("Time's up!", style: PText.title2.copyWith(color: PColors.ink))),
              const SizedBox(height: 6),
              Text(
                'You focused ${Fmt.duration((s.focusedSec(now) + s.overtimeSec(now)) ~/ 60)} on ${s.title}.',
                style: PText.body.copyWith(color: PColors.body),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              PrimaryButton(label: 'Wrap up', onPressed: () => c.end(EndReason.completed)),
              const SizedBox(height: 10),
              if (s.canKeepGoing)
                SecondaryButton(label: 'Keep going · +15 min', onPressed: c.keepGoing)
              else
                Text('Overtime is capped at 60 min.', style: PText.caption.copyWith(color: PColors.sub)),
              if (s.canKeepGoing) ...[
                const SizedBox(height: 8),
                Text('Overtime earns 1.5× points · $otLeft min left', style: PText.micro.copyWith(color: PColors.sub)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _ExitChoice { unblock, end }

/// D5: type "This is an emergency"; 2 uses/week unblock for 30 min, or end the session.
Future<void> showEmergencyExit(BuildContext context, WidgetRef ref) async {
  final now = DateTime.now();
  final left = await ref.read(sessionsRepoProvider).emergencyLeft(now);
  if (!context.mounted) return;
  final choice = await showPSheet<_ExitChoice>(context, (_) => _EmergencySheet(left: left, resetsOn: EmergencyRules.nextReset(now)));
  final c = ref.read(sessionProvider.notifier);
  switch (choice) {
    case _ExitChoice.unblock:
      final ok = await c.emergencyUnblock();
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No emergency unblocks left this week.')));
      }
    case _ExitChoice.end:
      await c.end(EndReason.emergencyEnd);
    case null:
      break;
  }
}

class _EmergencySheet extends StatefulWidget {
  const _EmergencySheet({required this.left, required this.resetsOn});
  final int left;
  final DateTime resetsOn;

  @override
  State<_EmergencySheet> createState() => _EmergencySheetState();
}

class _EmergencySheetState extends State<_EmergencySheet> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = EmergencyRules.isEmergencyConfirmed(_c.text);
    final left = widget.left;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Center(child: FluxArt(mood: FluxMood.comforting, width: 110)),
          const SizedBox(height: 8),
          Text('Need out?', style: PText.title2.copyWith(fontSize: 22, color: PColors.ink)),
          const SizedBox(height: 8),
          Text(
            left > 0
                ? '$left → ${left - 1} left this week · apps unblock for 30 min · points kept'
                : 'No unblocks left this week. They reset on ${Fmt.weekdayDayMonth(widget.resetsOn)}.',
            style: PText.body.copyWith(color: PColors.body),
          ),
          const SizedBox(height: 16),
          Text('Type "${EmergencyRules.emergencyPhrase}" to confirm', style: PText.micro.copyWith(color: PColors.body)),
          const SizedBox(height: 6),
          TextField(
            controller: _c,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: EmergencyRules.emergencyPhrase),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: left > 0 ? 'Unblock for 30 min' : 'Resets ${Fmt.weekdayShort(widget.resetsOn)}',
            onPressed: ok && left > 0 ? () => Navigator.pop(context, _ExitChoice.unblock) : null,
          ),
          const SizedBox(height: 10),
          SecondaryButton(label: 'End session', color: PColors.red, onPressed: ok ? () => Navigator.pop(context, _ExitChoice.end) : null),
          const SizedBox(height: 4),
          Center(child: PTextButton(label: 'Back to focus', onPressed: () => Navigator.pop(context))),
        ],
      ),
    );
  }
}
