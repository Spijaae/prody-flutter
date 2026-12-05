// Prody v5 design tokens. Source: Figma 2LpPHWbXeQOyy5K31kMTbu, section 3536:3107.
// Never hard-code colours, radii or shadows in widgets: use these.
import 'package:flutter/painting.dart';

abstract final class PColors {
  // Brand
  static const navy = Color(0xFF1E3A8A);
  static const navyD = Color(0xFF10245E);
  static const butter = Color(0xFFE9CF7A); // app icon ground, rewards (brand board 3515:1320)
  static const fluxBlue = Color(0xFFCFE4F8); // Flux body

  // Neutrals
  static const ink = Color(0xFF1F2633);
  static const body = Color(0xFF484848);
  static const sub = Color(0xFF6B7280);
  static const p4 = Color(0xFF8A94A6); // P4 bar/chip grey (Figma task card)
  static const line = Color(0xFFD6E1EA);
  static const bg = Color(0xFFF6F7F9);
  static const card = Color(0xFFFFFFFF);

  // Signals
  static const red = Color(0xFFA51D1D);
  static const green = Color(0xFF2BA51D);
  static const yellow = Color(0xFFFBBC05);
  static const orange = Color(0xFFE58344);
  static const blue = Color(0xFF32AAFF);
  static const sun = Color(0xFFEDDC21);
  static const moon = Color(0xFFF5DE9A);

  // Pastels
  static const pBlue = Color(0xFFDCE8FB);
  static const pGreen = Color(0xFFE3F4E1);
  static const pOrange = Color(0xFFFBE9DC);
  static const pTeal = Color(0xFFD7EFEC);
  static const pYellow = Color(0xFFFFF4D1);
  static const pRed = Color(0xFFF8E1E1);

  /// Soft glow under today's bar in Insights (Figma E2 #8196D0 at 40%).
  static const barGlow = Color(0x668196D0);

  /// Sheet colour on night planning screens (Evening).
  static const nightSheet = Color(0xFF16307A);

  /// Pressed edge under the white primary button on night screens.
  static const nightEdge = Color(0xFFB9C7EA);

  // Text on night backgrounds
  static const onNight = Color(0xFFFFFFFF);
  static const onNightSub = Color(0xB8FFFFFF); // 72%

  /// Priority colour (P1–P4). Always pair with words, never colour alone.
  static Color priority(int p) => switch (p) {
        1 => red,
        2 => orange,
        3 => blue,
        _ => p4,
      };

  static String priorityWord(int p) => switch (p) {
        1 => 'Do now',
        2 => 'Schedule',
        3 => 'Later',
        _ => 'Someday',
      };

  static Color priorityTint(int p) => switch (p) {
        1 => pRed,
        2 => pOrange,
        3 => pBlue,
        _ => Color(0xFFEEF0F3),
      };
}

abstract final class PGradients {
  static const sky = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFA0C4FF), Color(0xFFE9F1FF)],
  );
  static const night = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0B1A45), Color(0xFF16307A), Color(0xFF1E3A8A)],
  );
  static const sunset = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFA0C4FF), Color(0xFFF4C9AC), Color(0xFFF9E3C8)],
  );
  // Interpolated between sky and night; verify against C4 (3540:3472).
  static const twilight = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF5B7FD1), Color(0xFFA7B9E8)],
  );
}

abstract final class PRadius {
  static const r12 = 12.0; // chips, inputs
  static const r16 = 16.0; // cards, buttons
  static const r24 = 24.0; // session card, big cards
  static const r32 = 32.0; // sheet top corners
  static const pill = 999.0;
}

abstract final class PSpace {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0; // card padding
  static const s20 = 20.0; // screen side padding
  static const s24 = 24.0; // section gap
  static const s32 = 32.0;
  static const buttonHeight = 56.0;
  static const navPillHeight = 64.0;
  static const navPillInset = 16.0;
  static const minTap = 44.0;
  static const phoneMaxWidth = 480.0;
}

abstract final class PShadows {
  /// Tactile primary button: hard navy edge + soft glow.
  static const tactile = [
    BoxShadow(color: PColors.navyD, offset: Offset(0, 4), blurRadius: 0),
    BoxShadow(color: Color(0x291E3A8A), offset: Offset(0, 10), blurRadius: 20), // navy 16%
  ];

  /// Pressed state: the edge shrinks to 1 px.
  static const tactilePressed = [
    BoxShadow(color: PColors.navyD, offset: Offset(0, 1), blurRadius: 0),
    BoxShadow(color: Color(0x1F1E3A8A), offset: Offset(0, 4), blurRadius: 10),
  ];

  static const card = [
    BoxShadow(color: Color(0x141E3A8A), offset: Offset(0, 6), blurRadius: 16), // navy 8%
  ];
}

abstract final class PFonts {
  static const lato = 'Lato';
  static const serif = 'DMSerifText';
  static const timer = 'Geist'; // running-session numerals only
}

abstract final class PText {
  static const display = TextStyle(fontFamily: PFonts.lato, fontSize: 64, height: 72 / 64, fontWeight: FontWeight.w300, fontFeatures: [FontFeature.tabularFigures()]);
  static const title1 = TextStyle(fontFamily: PFonts.lato, fontSize: 32, height: 39 / 32, fontWeight: FontWeight.w900);
  static const title2 = TextStyle(fontFamily: PFonts.lato, fontSize: 24, height: 29 / 24, fontWeight: FontWeight.w700);
  static const headline = TextStyle(fontFamily: PFonts.lato, fontSize: 18, height: 22 / 18, fontWeight: FontWeight.w700);
  static const body = TextStyle(fontFamily: PFonts.lato, fontSize: 16, height: 21 / 16, fontWeight: FontWeight.w400);
  static const bodyStrong = TextStyle(fontFamily: PFonts.lato, fontSize: 16, height: 21 / 16, fontWeight: FontWeight.w600);
  static const caption = TextStyle(fontFamily: PFonts.lato, fontSize: 14, height: 17 / 14, fontWeight: FontWeight.w400);
  static const micro = TextStyle(fontFamily: PFonts.lato, fontSize: 12, height: 15 / 12, fontWeight: FontWeight.w600);
  /// Running-session countdown (Figma C3 3536:3359): Geist Bold 76, tight tracking.
  static const timer = TextStyle(fontFamily: PFonts.timer, fontSize: 76, height: 1.0, fontWeight: FontWeight.w700, letterSpacing: -1.52, fontFeatures: [FontFeature.tabularFigures()]);
  static const flux = TextStyle(fontFamily: PFonts.serif, fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w400);
}

abstract final class PMotion {
  static const press = Duration(milliseconds: 100);
  static const state = Duration(milliseconds: 200);
  static const sheet = Duration(milliseconds: 350);
  static const phase = Duration(milliseconds: 600);
}
