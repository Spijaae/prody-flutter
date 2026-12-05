import 'package:flutter/material.dart';

import '../core/theme/phase.dart';
import '../core/theme/tokens.dart';

/// Placeholder shell. M1 replaces this with MaterialApp.router + AppTheme + go_router.
class ProdyApp extends StatelessWidget {
  const ProdyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prody',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: PColors.navy, surface: PColors.bg),
        scaffoldBackgroundColor: PColors.bg,
        fontFamily: PFonts.lato,
      ),
      home: const _Hello(),
    );
  }
}

class _Hello extends StatelessWidget {
  const _Hello();

  @override
  Widget build(BuildContext context) {
    final phase = planningPhaseAt(DateTime.now());
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: phase.gradient),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(PSpace.s20),
            child: Text(
              'Prody is ready to build.',
              style: PText.title2.copyWith(color: phase.text),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
