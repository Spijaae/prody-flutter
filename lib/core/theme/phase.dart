import 'package:flutter/painting.dart';

import 'tokens.dart';

/// "Mode changes with the day" (PRD §7).
enum SkyPhase { day, twilight, sunset, night }

extension SkyPhaseX on SkyPhase {
  LinearGradient get gradient => switch (this) {
        SkyPhase.day => PGradients.sky,
        SkyPhase.twilight => PGradients.twilight,
        SkyPhase.sunset => PGradients.sunset,
        SkyPhase.night => PGradients.night,
      };

  bool get isDark => this == SkyPhase.night || this == SkyPhase.twilight;
  Color get text => isDark ? PColors.onNight : PColors.ink;
  Color get textSub => isDark ? PColors.onNightSub : PColors.sub;
}

/// Phase for the planning screens (Today etc.): night after the evening start.
/// [eveningStartMinute] defaults to 19:00 (1140), set in Me.
SkyPhase planningPhaseAt(DateTime localNow, {int eveningStartMinute = 1140}) {
  final minute = localNow.hour * 60 + localNow.minute;
  return minute >= eveningStartMinute ? SkyPhase.night : SkyPhase.day;
}
