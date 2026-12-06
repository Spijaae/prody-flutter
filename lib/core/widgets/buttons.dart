import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// Tactile primary button (Figma 3537:3229 / 3538:3777): 56 px, pill, navy, hard navyD edge.
/// Press: moves down 3 px and the edge shrinks to 1 px.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = PColors.navy,
    this.edge = PColors.navyD,
    this.icon,
    this.height = PSpace.buttonHeight,
    this.expand = true,
    this.textColor = PColors.onNight,
  });

  /// White variant for night backgrounds, where the navy button would disappear.
  const PrimaryButton.onNight({super.key, required this.label, required this.onPressed, this.icon, this.expand = true})
      : color = PColors.card,
        edge = PColors.nightEdge,
        height = PSpace.buttonHeight,
        textColor = PColors.navy;

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final Color edge;
  final Widget? icon;
  final double height;
  final bool expand;
  final Color textColor;

  /// Red destructive variant (D7 delete).
  const PrimaryButton.danger({super.key, required this.label, required this.onPressed})
      : color = PColors.red,
        edge = const Color(0xFF6E1212),
        icon = null,
        height = PSpace.buttonHeight,
        expand = true,
        textColor = PColors.onNight;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final edgeH = _down ? 1.0 : 4.0;
    final fill = enabled ? widget.color : PColors.line;
    final textColor = enabled ? widget.textColor : PColors.sub;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[widget.icon!, const SizedBox(width: 8)],
        Flexible(
          child: Text(
            widget.label,
            style: PText.bodyStrong.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: textColor),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled
            ? (_) {
                setState(() => _down = false);
                HapticFeedback.lightImpact();
                widget.onPressed!();
              }
            : null,
        child: FocusableActionDetector(
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            }),
          },
          enabled: enabled,
          mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: SizedBox(
            height: widget.height + 4,
            width: widget.expand ? double.infinity : null,
            child: AnimatedContainer(
              duration: PMotion.press,
              curve: Curves.easeOutCubic,
              margin: EdgeInsets.only(top: 4 - edgeH, bottom: edgeH),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(PRadius.pill),
                boxShadow: enabled
                    ? [
                        BoxShadow(color: widget.edge, offset: Offset(0, edgeH)),
                        BoxShadow(
                          color: widget.color.withValues(alpha: _down ? 0.12 : 0.16),
                          offset: Offset(0, _down ? 4 : 10),
                          blurRadius: _down ? 10 : 20,
                        ),
                      ]
                    : null,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// White secondary button with a line border and no hard edge.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onPressed, this.color = PColors.navy, this.night = false});

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final bool night;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: PSpace.buttonHeight,
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            // Navy tint (not plain white glass) so the label stays readable over light clouds.
            backgroundColor: night ? PColors.navy.withValues(alpha: 0.55) : PColors.card,
            foregroundColor: night ? PColors.onNight : color,
            side: BorderSide(color: night ? Colors.white.withValues(alpha: 0.32) : PColors.line),
            shape: const StadiumBorder(),
            textStyle: PText.bodyStrong.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          child: Text(label),
        ),
      );
}

/// Plain text button, used for "Skip", "Later", "Keep it".
class PTextButton extends StatelessWidget {
  const PTextButton({super.key, required this.label, required this.onPressed, this.color = PColors.navy});

  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: PSpace.minTap,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: color,
            textStyle: PText.bodyStrong.copyWith(fontWeight: FontWeight.w700),
          ),
          child: Text(label),
        ),
      );
}

/// Selectable pill (presets "25 min", reasons). Selected = navy tactile pill.
class ChoicePill extends StatelessWidget {
  const ChoicePill({super.key, required this.label, required this.selected, required this.onTap, this.leading});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: PMotion.state,
            constraints: const BoxConstraints(minHeight: PSpace.minTap),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? PColors.navy : PColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? PColors.navy : PColors.line),
              boxShadow: selected
                  ? const [
                      BoxShadow(color: PColors.navyD, offset: Offset(0, 3)),
                      BoxShadow(color: Color(0x291E3A8A), offset: Offset(0, 10), blurRadius: 20),
                    ]
                  : null,
            ),
            // Scales down instead of overflowing when four pills share a narrow row.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 6)],
                  Text(
                    label,
                    maxLines: 1,
                    style: PText.bodyStrong.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: selected ? PColors.onNight : PColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Round navy play button with the hard edge (session/task cards).
class PlayButton extends StatelessWidget {
  const PlayButton({super.key, required this.onPressed, this.size = 52, this.tooltip = 'Start focus', this.light = false});

  final VoidCallback? onPressed;
  final double size;
  final String tooltip;

  /// White disc with a navy triangle (C1 scheduled cards, task rows).
  final bool light;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: GestureDetector(
            onTap: onPressed,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: light ? PColors.card : PColors.navy,
                shape: BoxShape.circle,
                boxShadow: light
                    ? null
                    : const [
                        BoxShadow(color: PColors.navyD, offset: Offset(0, 4)),
                        BoxShadow(color: Color(0x291E3A8A), offset: Offset(0, 10), blurRadius: 20),
                      ],
              ),
              alignment: Alignment.center,
              child: Padding(
                padding: EdgeInsets.only(left: size * 0.06),
                child: PlayGlyph(size: size, color: light ? PColors.navy : PColors.onNight),
              ),
            ),
          ),
        ),
      );
}

/// The play triangle used on every play button, sized relative to its disc ([size]).
class PlayGlyph extends StatelessWidget {
  const PlayGlyph({super.key, required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size * 0.36, size * 0.4), painter: _Triangle(color));
}

class _Triangle extends CustomPainter {
  _Triangle(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, s.height / 2)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_Triangle old) => old.color != color;
}

/// Circular icon button, glass on night or white on day (··· button, back, close).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.child,
    required this.tooltip,
    required this.onPressed,
    this.night = false,
    this.size = 40,
    this.background,
  });

  final Widget child;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool night;
  final double size;

  /// Disc colour; defaults to frosted white (for sky headers). Use pBlue on white sheets.
  final Color? background;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: InkResponse(
            onTap: onPressed,
            radius: 26,
            child: SizedBox(
              width: PSpace.minTap,
              height: PSpace.minTap,
              child: Center(
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: background ?? (night ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.85)),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
}
