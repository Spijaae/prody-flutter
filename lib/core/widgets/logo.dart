import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'flux.dart';

/// Primary lockup (brand board 3515:1362): Flux + "Prody" wordmark in DM Serif Text.
/// Proportions from Figma: Flux width = 1.47 × font size, gap = 0.19 × font size.
class PLogo extends StatelessWidget {
  const PLogo({super.key, this.fontSize = 44, this.reverse = false, this.mark = true});

  final double fontSize;

  /// Reverse lockup for navy/night grounds: wordmark in white, Flux unchanged.
  final bool reverse;

  /// False = wordmark only, for screens that already show a big Flux (one Flux per screen).
  final bool mark;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Prody',
        header: true,
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mark) ...[
              FluxArt(width: fontSize * 1.47),
              SizedBox(width: fontSize * 0.19),
            ],
            Text(
              'Prody',
              style: PText.flux.copyWith(fontSize: fontSize, height: 1.35, color: reverse ? PColors.onNight : PColors.navy),
            ),
          ],
        ),
      );
}
