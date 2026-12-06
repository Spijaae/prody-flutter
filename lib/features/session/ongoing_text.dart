import '../../core/format.dart';
import '../../core/rules/session_machine.dart';

/// Text for the ongoing notification / Live Update (vivo Origin Island, status chip).
/// [line] goes under the title; [sub] is the small header text (task step, or what's blocked).
typedef OngoingText = ({String line, String sub});

OngoingText ongoingText(
  SessionState s,
  DateTime now, {
  int blockedCount = 0,
  String? stepLine,
}) {
  final leftMin = (s.remainingSec(now) + 59) ~/ 60;
  final blocked = blockedCount == 0
      ? 'Apps blocked'
      : '${s.blockListName ?? 'Block list'} · $blockedCount ${blockedCount == 1 ? 'app' : 'apps'} blocked';
  return switch (s.phase) {
    SessionPhase.paused => (line: 'Paused · $leftMin min left · apps unblocked', sub: stepLine ?? 'Flux is waiting. Resume to block apps again'),
    SessionPhase.onBreak => (
        line: 'Break · back at ${Fmt.hm(now.add(Duration(seconds: s.breakRemainingSec(now))))} · apps unblocked',
        sub: stepLine ?? '${Fmt.duration(s.focusedSec(now) ~/ 60)} focused so far',
      ),
    SessionPhase.overtime || SessionPhase.timeUp => (
        line: 'Overtime +${s.overtimeSec(now) ~/ 60} min · ${Fmt.duration(s.focusedSec(now) ~/ 60)} focused',
        sub: stepLine ?? blocked,
      ),
    _ => (line: '$leftMin min left · ends ${Fmt.hm(s.endsAt(now))}', sub: stepLine ?? blocked),
  };
}
