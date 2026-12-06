/// Pausing is deliberately hard (PRD 3.2): a long hold, then a "Leave Flux now?" sheet
/// that asks why and makes the user wait before "Pause anyway". Each pause in the same
/// session makes the next one harder. Points and Flux are never touched.
enum PauseReason { urgent, body, tired, distracted }

abstract final class PauseRules {
  /// Hold length: 3 s for the first pause, +2 s for each earlier pause, at most 9 s.
  static Duration hold(int pauseCount) => Duration(seconds: (3 + 2 * pauseCount.clamp(0, 3)).toInt());

  /// Seconds "Pause anyway" stays locked after the sheet opens: 10, then +5 per earlier pause, at most 30.
  static int waitSec(int pauseCount) => (10 + 5 * pauseCount.clamp(0, 4)).toInt();

  /// What the hold ring says as it fills (0–1).
  static String holdCaption(double t) => t <= 0
      ? 'Hold to pause'
      : t < 0.34
          ? 'Keep holding…'
          : t < 0.67
              ? 'Flux is still focusing'
              : 'Really leave now?';

  static String title(int pauseCount) => pauseCount == 0 ? 'Leave Flux now?' : 'Leaving again?';

  /// "You're 18 min in, 40% of the way. Pausing unblocks 13 apps until you come back."
  static String facts({required int focusedMin, required int percent, required int blockedCount, required int pauseCount}) {
    final apps = blockedCount == 1 ? '1 app' : '$blockedCount apps';
    final unblock = blockedCount > 0 ? ' Pausing unblocks $apps until you come back.' : ' Pausing stops the clock until you come back.';
    final again = pauseCount == 0 ? '' : ' This would be your ${_ordinal(pauseCount + 1)} pause in this session.';
    final where = focusedMin < 1 ? "You've only just started." : "You're $focusedMin min in, $percent% of the way.";
    return '$where$unblock$again';
  }

  static String label(PauseReason r) => switch (r) {
        PauseReason.urgent => 'Something urgent',
        PauseReason.body => 'Water or bathroom',
        PauseReason.tired => "I'm tired",
        PauseReason.distracted => 'Got distracted',
      };

  /// The nudge shown under a picked reason, or null when pausing is fair.
  static String? nudge(PauseReason r) => switch (r) {
        PauseReason.urgent => null,
        PauseReason.body || PauseReason.tired => 'A 5 min break fits better: your apps come back on their own.',
        PauseReason.distracted => "That pull is exactly what the block is for. Stay two more minutes; it usually passes.",
      };

  /// Reasons that have a better option than an open-ended pause.
  static bool suggestsBreak(PauseReason r) => r == PauseReason.body || r == PauseReason.tired;

  static String _ordinal(int n) => switch (n) {
        2 => '2nd',
        3 => '3rd',
        _ => '${n}th',
      };
}
