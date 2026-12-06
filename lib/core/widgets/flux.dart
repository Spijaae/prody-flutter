import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../rules/flux.dart';
import '../theme/tokens.dart';

/// Flux art variants (Figma 3513:1435 moods, 3513:1485 growth).
/// Never recolour, outline or stretch: always 4:3.
enum FluxMood { idle, talking, focused, happy, celebrating, comforting, sleepy, onBreak, sad }

extension FluxMoodX on FluxMood {
  String get asset => switch (this) {
        FluxMood.onBreak => 'assets/flux/mood_on_break.svg',
        _ => 'assets/flux/mood_$name.svg',
      };
}

extension FluxStageArt on FluxStage {
  String get asset => switch (this) {
        FluxStage.seed => 'assets/flux/stage_1_seed.svg',
        FluxStage.sprout => 'assets/flux/stage_2_sprout.svg',
        FluxStage.flux => 'assets/flux/stage_3_flux.svg',
        FluxStage.bloom => 'assets/flux/stage_4_bloom.svg',
      };
}

/// Flux at a given width (height is 3/4). Bobs gently unless reduced motion is on.
class FluxArt extends StatefulWidget {
  const FluxArt({super.key, this.mood = FluxMood.idle, this.stage, this.width = 120, this.bob = false});

  final FluxMood mood;

  /// When set, shows the growth art for this stage instead of a mood.
  final FluxStage? stage;
  final double width;
  final bool bob;

  @override
  State<FluxArt> createState() => _FluxArtState();
}

class _FluxArtState extends State<FluxArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.bob && !reduce) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asset = widget.stage?.asset ?? widget.mood.asset;
    final art = SvgPicture.asset(
      asset,
      width: widget.width,
      height: widget.width * 0.75,
      fit: BoxFit.contain,
      semanticsLabel: 'Flux',
    );
    if (!widget.bob) return art;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, (Curves.easeInOut.transform(_c.value) - 0.5) * 8),
        child: child,
      ),
      child: art,
    );
  }
}

/// Small round companion avatar: white disc with Flux inside (Figma 3536:3126).
class FluxAvatar extends StatelessWidget {
  const FluxAvatar({super.key, this.size = 48, this.mood = FluxMood.idle});

  final double size;
  final FluxMood mood;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: PColors.card,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Color(0x241E3A8A), offset: Offset(0, 4), blurRadius: 12)],
        ),
        alignment: const Alignment(0, 0.35),
        child: FluxArt(mood: mood, width: size * 0.875),
      );
}

/// Flux speech bubble (DM Serif Text, at most one per screen).
class FluxBubble extends StatelessWidget {
  const FluxBubble(this.text, {super.key, this.tailAt = 0.5, this.night = false});

  final String text;

  /// Where the tail sits along the top edge (0 = left, 0.5 = centre, 1 = right).
  /// Flux is drawn above the bubble, so the tail points up at it.
  final double tailAt;
  final bool night;

  @override
  Widget build(BuildContext context) {
    final bg = night ? PColors.card.withValues(alpha: 0.95) : PColors.card;
    return DecoratedBox(
      // One shape for body + tail, so the shadow wraps both and they never look detached.
      decoration: ShapeDecoration(color: bg, shape: _BubbleBorder(tailAt: tailAt), shadows: PShadows.card),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12 + _BubbleBorder.tailH, 16, 12),
        child: Text(text, style: PText.flux.copyWith(color: PColors.navy)),
      ),
    );
  }
}

/// Rounded rectangle with a soft tail on the top edge.
class _BubbleBorder extends ShapeBorder {
  const _BubbleBorder({required this.tailAt});
  final double tailAt;

  static const tailH = 9.0;
  static const tailW = 20.0;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final body = Rect.fromLTRB(rect.left, rect.top + tailH, rect.right, rect.bottom);
    const r = PRadius.r16;
    final cx = (rect.left + r + tailW / 2) + (rect.width - 2 * r - tailW) * tailAt.clamp(0.0, 1.0);
    final tail = Path()
      ..moveTo(cx - tailW / 2, body.top + 1)
      // Rounded tip: two quadratic curves meeting just under the apex.
      ..quadraticBezierTo(cx - 3, body.top - tailH + 2, cx, body.top - tailH)
      ..quadraticBezierTo(cx + 3, body.top - tailH + 2, cx + tailW / 2, body.top + 1)
      ..close();
    return Path.combine(PathOperation.union, Path()..addRRect(RRect.fromRectAndRadius(body, const Radius.circular(r))), tail);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}
