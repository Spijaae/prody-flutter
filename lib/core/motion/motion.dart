import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Prody motion kit. GSAP is a JavaScript library and can't run in Flutter, so this
/// mirrors its vocabulary with Flutter's own animation system: the same eases
/// (power/expo/back), staggered entrances, and short timelines. Everything collapses to
/// "no motion" when the system asks for reduced motion (CLAUDE.md rule 6).
abstract final class PEase {
  /// gsap "power2.out": default for things entering.
  static const out = Curves.easeOutCubic;

  /// gsap "power3.out": a little more glide, for page and sheet moves.
  static const outStrong = Curves.easeOutQuart;

  /// gsap "expo.out": counters and fills that should settle softly.
  static const expoOut = Curves.easeOutExpo;

  /// gsap "back.out(1.7)": small pops (a check, Flux growing).
  static const backOut = Curves.easeOutBack;

  /// gsap "power2.inOut": state cross-fades.
  static const inOut = Curves.easeInOutCubic;
}

abstract final class PMotionX {
  static const enter = Duration(milliseconds: 420);
  static const page = Duration(milliseconds: 320);
  static const stagger = Duration(milliseconds: 45);
  static const count = Duration(milliseconds: 1100);

  /// Stagger stops growing after this many items so long lists don't feel slow.
  static const maxStaggered = 8;

  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration staggerAt(int index) => stagger * index.clamp(0, maxStaggered);
}

/// Fades and lifts its child in once, when first built (gsap.from({opacity: 0, y})).
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.delay = Duration.zero, this.dy = 14, this.scale = 1, this.duration = PMotionX.enter});

  final Widget child;
  final Duration delay;
  final double dy;

  /// Starting scale (1 = none). Use ~0.92 for a soft pop.
  final double scale;
  final Duration duration;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: PEase.out);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (PMotionX.reduced(context)) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (_, child) {
          final v = _t.value;
          if (v == 1) return child!;
          return Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, widget.dy * (1 - v)),
              child: widget.scale == 1 ? child : Transform.scale(scale: widget.scale + (1 - widget.scale) * v, child: child),
            ),
          );
        },
      );
}

/// Counts a number up from 0 when first shown (and tweens on later changes).
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.builder, this.duration = PMotionX.count});
  final int value;
  final Widget Function(BuildContext context, int shown) builder;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (PMotionX.reduced(context)) return builder(context, value);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: PEase.expoOut,
      builder: (context, v, _) => builder(context, v.round()),
    );
  }
}

/// How a pushed screen enters.
enum PageMotion {
  /// Detail screens: slide in from the right with a fade (gsap x: 40 → 0, power3.out).
  slide,

  /// Full-screen moments (session, summary, shield): fade with a slight zoom.
  zoom,

  /// Onboarding steps: forward slide, shorter distance.
  step,
}

/// go_router page with Prody's transitions. Reduced motion: plain cut.
Page<void> pPage(GoRouterState state, Widget child, {PageMotion motion = PageMotion.slide}) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: PMotionX.page,
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (context, animation, secondary, child) {
        if (PMotionX.reduced(context)) return child;
        final a = CurvedAnimation(parent: animation, curve: PEase.outStrong, reverseCurve: Curves.easeInCubic);
        return switch (motion) {
          PageMotion.zoom => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
            ),
          PageMotion.slide || PageMotion.step => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: Offset(motion == PageMotion.step ? 0.12 : 0.2, 0), end: Offset.zero).animate(a),
                child: child,
              ),
            ),
        };
      },
    );

/// Bottom-nav tabs: keeps every branch alive (like IndexedStack) but cross-fades and lifts
/// the incoming tab instead of cutting.
class FadeBranches extends StatelessWidget {
  const FadeBranches({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final reduced = PMotionX.reduced(context);
    final d = reduced ? Duration.zero : const Duration(milliseconds: 240);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          IgnorePointer(
            ignoring: i != index,
            child: ExcludeSemantics(
              excluding: i != index,
              // The fade itself must keep ticking while a tab leaves; only the tab's own
              // content is paused (TickerMode inside the fade, not around it), otherwise the
              // outgoing tab freezes fully visible over the new one.
              child: AnimatedOpacity(
                opacity: i == index ? 1 : 0,
                duration: d,
                curve: PEase.inOut,
                child: AnimatedSlide(
                  offset: i == index ? Offset.zero : const Offset(0, 0.015),
                  duration: d,
                  curve: PEase.out,
                  child: TickerMode(enabled: i == index, child: children[i]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
