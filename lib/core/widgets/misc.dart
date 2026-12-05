import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../rules/emergency.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'p_icon.dart';

/// Keeps content in a phone-width column on wide windows (Windows desktop).
class PhoneColumn extends StatelessWidget {
  const PhoneColumn({super.key, required this.child});
  final Widget child;

  @override
  // heightFactor 1: never stretch vertically (inside bottomNavigationBar a plain Center
  // expands to the full screen height and the nav pill floats mid-screen).
  Widget build(BuildContext context) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: PSpace.phoneMaxWidth),
          child: child,
        ),
      );
}

/// Two-option toggle (List / Calendar, Week / Month). Figma 3536:3223.
class SegmentedToggle<T> extends StatelessWidget {
  const SegmentedToggle({super.key, required this.values, required this.selected, required this.onChanged, required this.labelOf, this.iconOf, this.iconOnlyWhenOff = false});

  final List<T> values;
  final T selected;
  final ValueChanged<T> onChanged;
  final String Function(T) labelOf;
  final PIcons Function(T)? iconOf;
  final bool iconOnlyWhenOff;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(22)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final v in values)
              Semantics(
                selected: v == selected,
                button: true,
                label: labelOf(v),
                excludeSemantics: true,
                child: Tooltip(
                  message: labelOf(v),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onChanged(v),
                    child: AnimatedContainer(
                      duration: PMotion.state,
                      constraints: const BoxConstraints(minHeight: 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: v == selected ? PColors.navy : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (iconOf != null) PIcon(iconOf!(v), size: 18, color: v == selected ? PColors.onNight : PColors.ink),
                          if (!(iconOnlyWhenOff && v != selected)) ...[
                            if (iconOf != null) const SizedBox(width: 6),
                            Text(labelOf(v),
                                style: PText.caption.copyWith(fontWeight: FontWeight.w700, color: v == selected ? PColors.onNight : PColors.ink)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Circular progress ring (Figma 3536:3348) with a glowing orb inside.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.progress, required this.child, this.size = 280, this.color = const Color(0xFFA0C4FF)});

  final double progress;
  final Widget child;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${(progress * 100).round()} percent done',
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(progress.clamp(0, 1), color),
            child: Center(child: child),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.p, this.color);
  final double p;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2 - 4;
    // Glow behind the orb.
    canvas.drawCircle(
      c,
      r * 0.95,
      Paint()
        ..color = const Color(0xFF3B6FE0).withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30),
    );
    // Orb.
    canvas.drawCircle(
      c,
      r * 0.84,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0xFF2C55C2), Color(0xFF1E3A8A)]).createShader(Rect.fromCircle(center: c, radius: r * 0.84)),
    );
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = Colors.white.withValues(alpha: 0.18);
    canvas.drawCircle(c, r, track);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * p, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.p != p || old.color != color;
}

/// Thin progress bar (Flux stage, setup checklist).
class ThinProgress extends StatelessWidget {
  const ThinProgress({super.key, required this.value, this.color = PColors.navy, this.track = PColors.pBlue, this.height = 8});
  final double value;
  final Color color;
  final Color track;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(value: value.clamp(0, 1), minHeight: height, color: color, backgroundColor: track),
      );
}

/// Shows a bottom sheet with Prody styling, max phone width.
Future<T?> showPSheet<T>(BuildContext context, WidgetBuilder builder, {bool night = false}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: PSpace.phoneMaxWidth),
      backgroundColor: PColors.card,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: builder(ctx),
      ),
    );

/// Typed-phrase confirmation sheet (D5 emergency / D7 delete). Returns true when confirmed.
class ConfirmTypedSheet extends StatefulWidget {
  const ConfirmTypedSheet({
    super.key,
    required this.title,
    required this.body,
    required this.phrase,
    required this.confirmLabel,
    this.cancelLabel = 'Keep it',
    this.danger = true,
    this.header,
  });

  final String title;
  final Widget body;
  final String phrase;
  final String confirmLabel;
  final String cancelLabel;
  final bool danger;
  final Widget? header;

  @override
  State<ConfirmTypedSheet> createState() => _ConfirmTypedSheetState();
}

class _ConfirmTypedSheetState extends State<ConfirmTypedSheet> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = EmergencyRules.matchesPhrase(_c.text, widget.phrase);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.header != null) ...[widget.header!, const SizedBox(height: 12)],
          Text(widget.title, style: PText.title2.copyWith(fontSize: 22)),
          const SizedBox(height: 8),
          widget.body,
          const SizedBox(height: 16),
          Text('Type "${widget.phrase}" to confirm', style: PText.micro.copyWith(color: PColors.body)),
          const SizedBox(height: 6),
          TextField(
            controller: _c,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: widget.phrase),
          ),
          const SizedBox(height: 20),
          widget.danger
              ? PrimaryButton.danger(label: widget.confirmLabel, onPressed: ok ? () => Navigator.pop(context, true) : null)
              : PrimaryButton(label: widget.confirmLabel, onPressed: ok ? () => Navigator.pop(context, true) : null),
          const SizedBox(height: 4),
          Center(child: PTextButton(label: widget.cancelLabel, onPressed: () => Navigator.pop(context, false))),
        ],
      ),
    );
  }
}

/// Section heading row: title + trailing caption.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.count});
  final String title;
  final Widget? trailing;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Row(
          children: [
            Text(title, style: PText.headline.copyWith(fontSize: 18)),
            if (count != null) ...[
              const SizedBox(width: 8),
              Text('$count', style: PText.body.copyWith(fontSize: 15, color: PColors.sub)),
            ],
            const Spacer(),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

/// Inline stat: big number and a caption under it.
class InlineStat extends StatelessWidget {
  const InlineStat({super.key, required this.value, required this.label, this.color = PColors.ink, this.night = false});
  final String value;
  final String label;
  final Color color;
  final bool night;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: PText.headline.copyWith(fontSize: 20, color: night ? PColors.onNight : color)),
          const SizedBox(height: 2),
          Text(label, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: night ? PColors.onNightSub : PColors.sub)),
        ],
      );
}
