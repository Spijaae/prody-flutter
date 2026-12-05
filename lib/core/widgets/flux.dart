import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../rules/flux.dart';
import '../theme/tokens.dart';

/// Flux art variants (Figma 3513:1435 moods, 3513:1485 growth).
/// Never recolour, outline or stretch: always 4:3.
enum FluxMood { idle, talking, focused, happy, celebrating, comforting, sleepy, onBreak }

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
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3));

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
  const FluxBubble(this.text, {super.key, this.tailLeft = true, this.night = false});

  final String text;
  final bool tailLeft;
  final bool night;

  @override
  Widget build(BuildContext context) {
    final bg = night ? PColors.card.withValues(alpha: 0.95) : PColors.card;
    return CustomPaint(
      painter: _BubbleTail(color: bg, left: tailLeft),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(PRadius.r16),
          boxShadow: PShadows.card,
        ),
        child: Text(text, style: PText.flux.copyWith(color: PColors.navy)),
      ),
    );
  }
}

class _BubbleTail extends CustomPainter {
  _BubbleTail({required this.color, required this.left});
  final Color color;
  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 18;
    final x = left ? 0.0 : size.width;
    final d = left ? -8.0 : 8.0;
    final path = Path()
      ..moveTo(x, y - 6)
      ..lineTo(x + d, y + 4)
      ..lineTo(x, y + 8)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BubbleTail old) => old.color != color || old.left != left;
}
