import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'misc.dart';
import 'sky.dart';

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

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: night ? const Color(0xFF16307A) : PColors.bg,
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
                      color: night ? const Color(0xFF16307A) : PColors.bg,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(PRadius.r32)),
                    ),
                    // Under the shell, padding.bottom = nav pill (+ session island) height.
                    padding: EdgeInsets.fromLTRB(
                      PSpace.s20,
                      22,
                      PSpace.s20,
                      bottom != null ? 24 : math.max(bottomPadding, MediaQuery.paddingOf(context).bottom + PSpace.s24),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                  ),
                ),
              ],
            ),
          ),
          if (bottom != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                minimum: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: PhoneColumn(child: bottom!),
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
                child: Text(text, style: PText.title1.copyWith(fontSize: 30, color: night ? PColors.onNight : PColors.navy)),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}
