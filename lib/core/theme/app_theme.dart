import 'package:flutter/material.dart';

import 'tokens.dart';

/// ThemeData built only from tokens. Widgets should still prefer PText/PColors.
abstract final class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: PColors.navy,
      primary: PColors.navy,
      surface: PColors.bg,
      error: PColors.red,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: PColors.bg,
      fontFamily: PFonts.lato,
      textTheme: const TextTheme(
        displayLarge: PText.display,
        headlineLarge: PText.title1,
        headlineMedium: PText.title2,
        titleLarge: PText.headline,
        bodyLarge: PText.body,
        bodyMedium: PText.body,
        labelLarge: PText.bodyStrong,
        bodySmall: PText.caption,
        labelSmall: PText.micro,
      ).apply(bodyColor: PColors.ink, displayColor: PColors.ink),
      splashFactory: InkSparkle.splashFactory,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PColors.card,
        hintStyle: PText.body.copyWith(color: PColors.sub),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PRadius.r12),
          borderSide: const BorderSide(color: PColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PRadius.r12),
          borderSide: const BorderSide(color: PColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PRadius.r12),
          borderSide: const BorderSide(color: PColors.navy, width: 1.5),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(PColors.card),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? PColors.navy : PColors.line,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: PColors.card,
        showDragHandle: true,
        dragHandleColor: PColors.line,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(PRadius.r32)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: PColors.ink,
        behavior: SnackBarBehavior.floating,
        contentTextStyle: PText.body.copyWith(color: PColors.onNight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PRadius.r16)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: PColors.ink, borderRadius: BorderRadius.circular(8)),
        textStyle: PText.micro.copyWith(color: PColors.onNight),
      ),
    );
  }
}
