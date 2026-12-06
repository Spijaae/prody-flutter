import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/session_machine.dart';
import 'package:prody/features/session/ongoing_text.dart';

void main() {
  final t0 = DateTime(2026, 12, 6, 16, 0);
  SessionState start() => SessionMachine.start(runId: 'r', title: 'Deep work', plannedMin: 25, now: t0, blockListName: 'Distractions');

  test('focus: minutes left, end time, what is blocked', () {
    final s = start();
    final t = ongoingText(s, t0.add(const Duration(minutes: 7)), blockedCount: 3);
    expect(t.line, '18 min left · ends 16:25');
    expect(t.sub, 'Distractions · 3 apps blocked');
  });

  test('focus with a task step shows the step instead', () {
    final t = ongoingText(start(), t0, blockedCount: 3, stepLine: 'Step 1 of 2 · Audit colour tokens');
    expect(t.sub, 'Step 1 of 2 · Audit colour tokens');
  });

  test('paused says apps are unblocked', () {
    final now = t0.add(const Duration(minutes: 5));
    final s = SessionMachine.pause(start(), now);
    expect(ongoingText(s, now.add(const Duration(minutes: 3))).line, 'Paused · 20 min left · apps unblocked');
  });

  test('break shows when focus resumes', () {
    final now = t0.add(const Duration(minutes: 10));
    final s = SessionMachine.startBreak(start(), now, minutes: 5);
    expect(ongoingText(s, now).line, 'Break · back at 16:15 · apps unblocked');
  });
}
