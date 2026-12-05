/// Emergency exit and typed-confirmation rules (PRD §3.4, §3.6).
abstract final class EmergencyRules {
  static const usesPerWeek = 2;
  static const unblockDuration = Duration(minutes: 30);
  static const emergencyPhrase = 'This is an emergency';
  static const deletePhrase = 'delete focus';

  /// Start of the week (Monday 00:00, local) containing [localNow].
  static DateTime weekStart(DateTime localNow) {
    final d = DateTime(localNow.year, localNow.month, localNow.day);
    return d.subtract(Duration(days: d.weekday - DateTime.monday));
  }

  /// When the allowance resets: next Monday 00:00 local.
  static DateTime nextReset(DateTime localNow) {
    final s = weekStart(localNow);
    return DateTime(s.year, s.month, s.day + 7);
  }

  /// Uses left this week, given the local times of past emergency unblocks.
  static int usesLeft(DateTime localNow, Iterable<DateTime> usedAtLocal) {
    final start = weekStart(localNow);
    final end = nextReset(localNow);
    final used = usedAtLocal.where((t) => !t.isBefore(start) && t.isBefore(end)).length;
    final left = usesPerWeek - used;
    return left < 0 ? 0 : left;
  }

  /// Case-insensitive, trimmed, inner spaces collapsed.
  static bool matchesPhrase(String input, String phrase) => _norm(input) == _norm(phrase);

  static bool isEmergencyConfirmed(String input) => matchesPhrase(input, emergencyPhrase);
  static bool isDeleteConfirmed(String input) => matchesPhrase(input, deletePhrase);

  static String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
