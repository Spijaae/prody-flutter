import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'buttons.dart';
import 'p_icon.dart';
import '../motion/motion.dart';

/// Blue "Up next" session card (Figma 3536:3144).
class SessionCard extends StatelessWidget {
  const SessionCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.onPlay,
    this.color = PColors.pBlue,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final VoidCallback? onPlay;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 120),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(PRadius.r24)),
        child: Row(
          children: [
            PlayButton(onPressed: onPlay, tooltip: 'Start $title'),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(eyebrow, style: PText.micro.copyWith(fontWeight: FontWeight.w700, color: PColors.navy.withValues(alpha: 0.8))),
                  const SizedBox(height: 2),
                  Text(title, style: PText.title2.copyWith(fontSize: 20), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(subtitle, style: PText.caption.copyWith(color: PColors.body)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Small scheduled session tile (C1): white play disc, title, meta.
class ScheduleTile extends StatelessWidget {
  const ScheduleTile({super.key, required this.title, required this.meta, required this.color, this.onPlay, this.onTap});

  final String title;
  final String meta;
  final Color color;
  final VoidCallback? onPlay;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(PRadius.r24),
        child: InkWell(
          borderRadius: BorderRadius.circular(PRadius.r24),
          onTap: onTap,
          child: Container(
            height: double.infinity,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlayButton(onPressed: onPlay, size: 40, light: true, tooltip: 'Start $title now'),
                const Spacer(),
                Text(title, style: PText.bodyStrong.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(meta,
                    style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.body),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      );
}

/// Priority chip "P1" tinted by the priority colour.
class PriorityChip extends StatelessWidget {
  const PriorityChip(this.priority, {super.key, this.showWord = false});
  final int priority;
  final bool showWord;

  @override
  Widget build(BuildContext context) {
    final c = PColors.priority(priority);
    return Semantics(
      label: 'Priority $priority, ${PColors.priorityWord(priority)}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(
          showWord ? 'P$priority · ${PColors.priorityWord(priority)}' : 'P$priority',
          style: PText.micro.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: c),
        ),
      ),
    );
  }
}

/// Round checkbox used by task rows.
class DoneCircle extends StatelessWidget {
  const DoneCircle({super.key, required this.done, required this.onChanged, this.color = PColors.line, this.size = 24});

  final bool done;
  final ValueChanged<bool> onChanged;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: done,
        label: done ? 'Mark as not done' : 'Mark as done',
        child: InkResponse(
          onTap: () => onChanged(!done),
          radius: 22,
          child: SizedBox(
            width: PSpace.minTap,
            height: PSpace.minTap,
            child: Center(
              child: AnimatedContainer(
                duration: PMotion.state,
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? PColors.green : Colors.transparent,
                  border: Border.all(color: done ? PColors.green : color, width: 2),
                ),
                // Check pops in (back.out) when ticked.
                child: AnimatedSwitcher(
                  duration: PMotionX.reduced(context) ? Duration.zero : const Duration(milliseconds: 260),
                  switchInCurve: PEase.backOut,
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: done
                      ? Center(key: const ValueKey(true), child: PIcon(PIcons.check, size: size * 0.66, color: PColors.onNight))
                      : const SizedBox.shrink(key: ValueKey(false)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Task card (Figma 3536:3240): colour bar, optional play, title, P chip + meta, done circle.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.title,
    required this.priority,
    required this.meta,
    required this.done,
    required this.onToggle,
    this.onPlay,
    this.onTap,
  });

  final String title;
  final int priority;
  final String meta;
  final bool done;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onPlay;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bar = PColors.priority(priority);
    return Material(
      color: PColors.card,
      borderRadius: BorderRadius.circular(PRadius.r16),
      child: InkWell(
        borderRadius: BorderRadius.circular(PRadius.r16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 70),
          padding: const EdgeInsets.fromLTRB(11, 12, 4, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PRadius.r16),
            border: Border.all(color: PColors.line),
            boxShadow: const [BoxShadow(color: Color(0x0D1E3A8A), offset: Offset(0, 4), blurRadius: 12)],
          ),
          child: Row(
            children: [
              Container(width: 5, height: 38, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 11),
              if (onPlay != null && !done) ...[
                _SoftPlay(onTap: onPlay!, title: title),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PText.bodyStrong.copyWith(
                        fontWeight: FontWeight.w700,
                        color: done ? PColors.ink.withValues(alpha: 0.45) : PColors.ink,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        PriorityChip(priority),
                        const SizedBox(width: 8),
                        Flexible(
                          child:
                              Text(meta, style: PText.caption.copyWith(fontSize: 13, color: PColors.sub), overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              DoneCircle(done: done, onChanged: onToggle),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoftPlay extends StatelessWidget {
  const _SoftPlay({required this.onTap, required this.title});
  final VoidCallback onTap;
  final String title;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Focus on $title',
        child: Semantics(
          button: true,
          label: 'Focus on $title',
          excludeSemantics: true,
          child: InkResponse(
            onTap: onTap,
            radius: 22,
            // 44×44 tap target around the 38px disc.
            child: SizedBox(
              width: PSpace.minTap,
              height: PSpace.minTap,
              child: Center(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(color: PColors.pBlue, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 2),
                    child: PlayGlyph(size: 34, color: PColors.navy),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Timeline block on Today (Figma 3536:3158): rail marker + tinted card.
class TimelineBlock extends StatelessWidget {
  const TimelineBlock({
    super.key,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.priority,
    required this.done,
    required this.onToggle,
    this.onTap,
    this.isFocus = false,
    this.isFirst = false,
    this.isLast = false,
  });

  final String title;
  final String subtitle;
  final String trailing;
  final int priority;
  final bool done;
  final bool isFocus;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onTap;
  final bool isFirst;
  final bool isLast;

  Color get _accent => done ? PColors.green : (isFocus ? PColors.navy : PColors.priority(priority));
  Color get _tint => done ? PColors.pGreen : (isFocus ? PColors.pBlue : PColors.priorityTint(priority));

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 44,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: isFirst ? 22 : 0,
                    bottom: isLast ? null : 0,
                    height: isLast ? 22 : null,
                    child: Container(width: 2, color: PColors.line),
                  ),
                  Positioned(top: 0, child: DoneCircle(done: done, onChanged: onToggle, color: _accent, size: 26)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: _tint,
                  borderRadius: BorderRadius.circular(PRadius.r16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(PRadius.r16),
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: PText.bodyStrong.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: done ? PColors.ink.withValues(alpha: 0.45) : PColors.ink,
                                    decoration: done ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(subtitle,
                                    style: PText.micro.copyWith(
                                        fontWeight: FontWeight.w400, color: done ? PColors.body.withValues(alpha: 0.6) : PColors.body)),
                              ],
                            ),
                          ),
                          Text(trailing,
                              style: PText.micro.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: done ? PColors.green : (priority == 4 && !isFocus ? PColors.sub : _accent))),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// White rounded card with the soft navy shadow.
class PCard extends StatelessWidget {
  const PCard({super.key, required this.child, this.padding = const EdgeInsets.all(PSpace.s16), this.color = PColors.card});
  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(PRadius.r16), boxShadow: PShadows.card),
        child: child,
      );
}

/// Settings-style row: icon, label, value, chevron.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.icon, required this.label, this.value, this.onTap, this.trailing});

  final PIcons icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PRadius.r12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              PIcon(icon, size: 20, color: PColors.sub),
              const SizedBox(width: 12),
              // Label gets the larger share; the value is secondary and ellipsizes first.
              Expanded(flex: 3, child: Text(label, style: PText.body.copyWith(fontSize: 15))),
              if (value != null) ...[
                const SizedBox(width: 12),
                Expanded(
                    flex: 2,
                    child: Text(value!,
                        style: PText.caption.copyWith(color: PColors.sub), textAlign: TextAlign.end, overflow: TextOverflow.ellipsis)),
              ],
              if (trailing != null) trailing!,
              if (onTap != null && trailing == null) ...[
                const SizedBox(width: 4),
                const PIcon(PIcons.chevR, size: 18, color: PColors.sub),
              ],
            ],
          ),
        ),
      );
}

/// Small pastel badge with an icon, used for alerts and inline stats.
class AlertCard extends StatelessWidget {
  const AlertCard(
      {super.key,
      required this.icon,
      required this.title,
      required this.subtitle,
      required this.action,
      required this.onAction,
      this.color = PColors.pYellow,
      this.accent = PColors.orange});

  final PIcons icon;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onAction;
  final Color color;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(PRadius.r16)),
        child: Row(
          children: [
            PIcon(icon, size: 20, color: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: PColors.ink)),
                  Text(subtitle, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.body)),
                ],
              ),
            ),
            TextButton(onPressed: onAction, child: Text(action, style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: accent))),
          ],
        ),
      );
}
