/// Flux growth rules (PRD §5). Flux grows by total focus time and never shrinks.
enum FluxStage { seed, sprout, flux, bloom }

extension FluxStageX on FluxStage {
  /// 1-based number for "stage 3 of 4".
  int get number => index + 1;

  String get label => switch (this) {
        FluxStage.seed => 'Seed',
        FluxStage.sprout => 'Sprout',
        FluxStage.flux => 'Flux',
        FluxStage.bloom => 'Bloom',
      };
}

abstract final class FluxRules {
  static const stageCount = 4;
  static const fluxAtMin = 10 * 60; // 10 h
  static const bloomAtMin = 50 * 60; // 50 h

  /// Minimum length of the first completed session that hatches the seed.
  static const hatchMinSessionMin = 5;

  static FluxStage stageFor({required int totalFocusMin, required bool hasCompletedSession}) {
    if (totalFocusMin >= bloomAtMin) return FluxStage.bloom;
    if (totalFocusMin >= fluxAtMin) return FluxStage.flux;
    if (hasCompletedSession) return FluxStage.sprout;
    return FluxStage.seed;
  }

  /// Minutes still needed to reach the next stage, or null at Bloom / before hatching.
  static int? minutesToNext({required int totalFocusMin, required bool hasCompletedSession}) {
    final stage = stageFor(totalFocusMin: totalFocusMin, hasCompletedSession: hasCompletedSession);
    return switch (stage) {
      FluxStage.seed => null, // hatches on the first completed session, not by minutes
      FluxStage.sprout => fluxAtMin - totalFocusMin,
      FluxStage.flux => bloomAtMin - totalFocusMin,
      FluxStage.bloom => null,
    };
  }

  /// Progress 0–1 within the current stage (for the Flux progress bar in C6/C7/E3).
  static double progressInStage({required int totalFocusMin, required bool hasCompletedSession}) {
    final stage = stageFor(totalFocusMin: totalFocusMin, hasCompletedSession: hasCompletedSession);
    return switch (stage) {
      FluxStage.seed => 0.0,
      FluxStage.sprout => (totalFocusMin / fluxAtMin).clamp(0.0, 1.0),
      FluxStage.flux => ((totalFocusMin - fluxAtMin) / (bloomAtMin - fluxAtMin)).clamp(0.0, 1.0),
      FluxStage.bloom => 1.0,
    };
  }

  /// True when a session moved Flux to a new stage, so C7 "Flux grew" should show.
  static bool grew({
    required int beforeMin,
    required bool hadCompletedBefore,
    required int afterMin,
    required bool hasCompletedAfter,
  }) =>
      stageFor(totalFocusMin: afterMin, hasCompletedSession: hasCompletedAfter).index >
      stageFor(totalFocusMin: beforeMin, hasCompletedSession: hadCompletedBefore).index;
}
