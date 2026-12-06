import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'misc.dart';
import 'sky.dart';
import '../motion/motion.dart';

/// Planning screen layout: sky band on top with header content, and a rounded
/// sheet (r32) that scrolls over it. Keeps a phone column on wide windows.
class PlanningScaffold extends StatelessWidget {
  const PlanningScaffold({
    super.key,
    required this.header,
    required this.children,
    this.skyHeight = 330,
    this.sheetTop = 248,
    this.night = false,
    this.showSun = true,
    this.bottomPadding = 120,
    this.bottom,
  });

  final Widget header;
  final List<Widget> children;
  final double skyHeight;
  final double sheetTop;
  final bool night;
  final bool showSun;
  final double bottomPadding;

  /// Fixed bottom area (primary button) instead of the nav pill.
  final Widget? bottom;

  static List<Widget> _staggered(List<Widget> children) {
    var i = 0;
    return [
      for (final c in children)
        // Spacers don't animate and don't take a stagger slot.
        if (c is SizedBox && c.child == null) c else Reveal(delay: PMotionX.staggerAt(i++), child: c),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final sheet = night ? PColors.nightSheet : PColors.bg;
    return Scaffold(
      backgroundColor: sheet,
      // With extendBody, padding.bottom below is the height of the bottom area (or of the
      // shell's nav pill + island), so the last item always scrolls clear of it.
      extendBody: true,
      bottomNavigationBar: bottom == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [sheet.withValues(alpha: 0), sheet.withValues(alpha: 0.95), sheet],
                  stops: const [0, 0.3, 1],
                ),
              ),
              child: SafeArea(
                minimum: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Padding(padding: const EdgeInsets.only(top: 24), child: PhoneColumn(child: bottom!)),
              ),
            ),
      body: Stack(
        children: [
          Positioned(left: 0, right: 0, top: 0, child: SkyHeader(height: skyHeight + top, night: night, showSun: showSun)),
          PhoneColumn(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: sheetTop + top - 47,
                    child: Padding(padding: EdgeInsets.only(top: top), child: header),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Container(
                    constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height - sheetTop),
                    decoration: BoxDecoration(
                      color: sheet,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(PRadius.r32)),
                    ),
                    // Under the shell, padding.bottom = nav pill (+ session island) height.
                    padding: EdgeInsets.fromLTRB(
                      PSpace.s20,
                      22,
                      PSpace.s20,
                      bottom != null
                          ? MediaQuery.paddingOf(context).bottom + PSpace.s24
                          : math.max(bottomPadding, MediaQuery.paddingOf(context).bottom + PSpace.s24),
                    ),
                    // Content enters staggered, top to bottom (gsap stagger 0.045, power2.out).
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _staggered(children)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Big screen title used on Tasks/Focus/Insights/Me ("Tasks", Lato Black 30, navy).
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.text, {super.key, this.trailing, this.night = false});
  final String text;
  final Widget? trailing;
  final bool night;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 17, 20, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                // One line that shrinks to fit, so long titles at big text sizes stay inside the header.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(text, maxLines: 1, style: PText.title1.copyWith(fontSize: 30, color: night ? PColors.onNight : PColors.navy)),
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}
