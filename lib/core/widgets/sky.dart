import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/phase.dart';
import '../theme/tokens.dart';

/// A soft 3D cloud from Figma ("Cloud (iteration 1)").
class Cloud extends StatelessWidget {
  const Cloud({super.key, required this.width, this.flip = false, this.opacity = 1});

  final double width;
  final bool flip;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    Widget img = Image.asset('assets/sky/cloud.png', width: width, height: width * 464 / 523, fit: BoxFit.contain);
    if (flip) img = Transform.flip(flipX: true, child: img);
    if (opacity < 1) img = Opacity(opacity: opacity, child: img);
    return ExcludeSemantics(child: img);
  }
}

/// Sun with a blurred glow (Figma "Sun" + "Sun glow").
class Sun extends StatelessWidget {
  const Sun({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 1.6,
        height: size * 1.6,
        child: CustomPaint(painter: _SunPainter(size)),
      );
}

class _SunPainter extends CustomPainter {
  _SunPainter(this.r);
  final double r;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    canvas.drawCircle(
      c,
      r * 0.55,
      Paint()
        ..color = PColors.sun
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(c, r / 2, Paint()..color = PColors.sun);
  }

  @override
  bool shouldRepaint(_SunPainter old) => old.r != r;
}

/// Crescent moon for evening screens.
class Moon extends StatelessWidget {
  const Moon({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MoonPainter());
}

class _MoonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = s.width / 2;
    final outer = Path()..addOval(Rect.fromCircle(center: Offset(r, r), radius: r));
    final inner = Path()..addOval(Rect.fromCircle(center: Offset(r * 1.45, r * 0.7), radius: r * 0.85));
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = PColors.moon,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Night sky stars, positioned by fraction so they scale with the screen.
class Stars extends StatelessWidget {
  const Stars({super.key, this.seed = 7, this.count = 14, this.heightFraction = 0.45});
  final int seed;
  final int count;
  final double heightFraction;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(size: Size.infinite, painter: _StarPainter(seed, count, heightFraction)),
      );
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.seed, this.count, this.hf);
  final int seed;
  final int count;
  final double hf;

  @override
  void paint(Canvas canvas, Size s) {
    final rnd = math.Random(seed);
    for (var i = 0; i < count; i++) {
      final p = Offset(rnd.nextDouble() * s.width, 60 + rnd.nextDouble() * (s.height * hf));
      final r = 1.2 + rnd.nextDouble() * 1.1;
      canvas.drawCircle(p, r, Paint()..color = Colors.white.withValues(alpha: 0.45 + rnd.nextDouble() * 0.5));
    }
  }

  @override
  bool shouldRepaint(_StarPainter old) => false;
}

/// Full-screen phase gradient with optional clouds that drift slowly (off with reduced motion).
class SkyBackground extends StatefulWidget {
  const SkyBackground({super.key, required this.phase, required this.child, this.clouds = true, this.stars = true});

  final SkyPhase phase;
  final Widget child;
  final bool clouds;
  final bool stars;

  @override
  State<SkyBackground> createState() => _SkyBackgroundState();
}

class _SkyBackgroundState extends State<SkyBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final night = widget.phase == SkyPhase.night;
    return AnimatedContainer(
      duration: PMotion.phase,
      decoration: BoxDecoration(gradient: widget.phase.gradient),
      child: Stack(
        children: [
          // Stars fade in/out with the sky instead of popping.
          if (widget.stars)
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: night ? 1 : 0,
                duration: PMotion.phase,
                child: const Stars(),
              ),
            ),
          if (widget.clouds)
            AnimatedBuilder(
              animation: _drift,
              builder: (context, _) {
                final dx = (_drift.value - 0.5) * 24;
                return Stack(
                  children: [
                    Positioned(
                      left: -80 + dx,
                      bottom: 0,
                      child: Cloud(width: 240, opacity: night ? 0.22 : 0.9),
                    ),
                    Positioned(
                      right: -60 - dx,
                      bottom: -30,
                      child: Cloud(width: 200, flip: true, opacity: night ? 0.18 : 0.9),
                    ),
                  ],
                );
              },
            ),
          Positioned.fill(child: widget.child),
        ],
      ),
    );
  }
}

/// Header sky used on planning tabs: gradient band with clouds and sun/moon.
class SkyHeader extends StatelessWidget {
  const SkyHeader({super.key, required this.height, this.night = false, this.showSun = true, this.leftCloud = true});

  final double height;
  final bool night;
  final bool showSun;
  final bool leftCloud;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: night ? PGradients.night : PGradients.sky),
              ),
            ),
            if (night) const Positioned.fill(child: Stars(count: 10, heightFraction: 0.6)),
            if (leftCloud) Positioned(left: -46, top: 30, child: Cloud(width: 200, opacity: night ? 0.25 : 1)),
            Positioned(right: -42, top: 0, child: Cloud(width: 170, flip: true, opacity: night ? 0.25 : 1)),
            if (showSun)
              Positioned(
                right: 50,
                top: 44,
                child: night ? const Moon(size: 44) : const Sun(size: 56),
              ),
          ],
        ),
      );
}

/// Frosted glass panel (nav pill, chips on night).
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 32, this.night = false, this.padding, this.shadow = true});

  final Widget child;
  final double radius;
  final bool night;
  final EdgeInsets? padding;
  final bool shadow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadow ? const [BoxShadow(color: Color(0x241E3A8A), offset: Offset(0, 12), blurRadius: 32)] : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                color: night ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: night ? Colors.white.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.9)),
              ),
              child: child,
            ),
          ),
        ),
      );
}
