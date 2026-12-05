/// Points rules (PRD §4). Pure Dart; no Flutter imports.
abstract final class PointsRules {
  /// 10 points per 25 focused minutes, pro-rated and floored.
  static const pointsPer25 = 10;

  /// Overtime minutes earn 1.5× the normal rate.
  static const overtimeMultiplier = 1.5;

  /// Overtime counts (and the session may run) for at most 60 minutes.
  static const overtimeCapMin = 60;

  /// One-time reward per setup-checklist item (B6).
  static const setupItem = 50;

  /// Points for [focusedMin] planned-time minutes plus [overtimeMin] overtime minutes.
  /// Overtime above the cap is ignored. Negative inputs count as 0.
  static int forSession({required int focusedMin, int overtimeMin = 0}) {
    final base = _clamp0(focusedMin) * pointsPer25 / 25;
    final otMin = _clamp0(overtimeMin) > overtimeCapMin ? overtimeCapMin : _clamp0(overtimeMin);
    final ot = otMin * pointsPer25 / 25 * overtimeMultiplier;
    return (base + ot).floor();
  }

  /// True when the overtime has reached the cap and the session must end.
  static bool overtimeCapReached(int overtimeMin) => overtimeMin >= overtimeCapMin;

  static int _clamp0(int v) => v < 0 ? 0 : v;
}
