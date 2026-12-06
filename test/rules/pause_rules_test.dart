import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/pause_rules.dart';
import 'package:prody/core/rules/session_machine.dart';

void main() {
  group('PauseRules', () {
    test('hold grows with each pause, capped at 9 s', () {
      expect(PauseRules.hold(0), const Duration(seconds: 3));
      expect(PauseRules.hold(1), const Duration(seconds: 5));
      expect(PauseRules.hold(3), const Duration(seconds: 9));
      expect(PauseRules.hold(10), const Duration(seconds: 9));
    });
    test('wait before "Pause anyway" grows, capped at 30 s', () {
      expect(PauseRules.waitSec(0), 10);
      expect(PauseRules.waitSec(2), 20);
      expect(PauseRules.waitSec(9), 30);
    });
    test('facts say what pausing costs', () {
      expect(PauseRules.facts(focusedMin: 18, percent: 40, blockedCount: 13, pauseCount: 0),
          "You're 18 min in, 40% of the way. Pausing unblocks 13 apps until you come back.");
      expect(PauseRules.facts(focusedMin: 5, percent: 10, blockedCount: 1, pauseCount: 1),
          contains('1 app until'));
      expect(PauseRules.facts(focusedMin: 5, percent: 10, blockedCount: 0, pauseCount: 2), endsWith('your 3rd pause in this session.'));
    });
    test('the first minute says so instead of "0 min in"', () {
      expect(PauseRules.facts(focusedMin: 0, percent: 0, blockedCount: 2, pauseCount: 0), startsWith("You've only just started."));
    });
    test('body and tired suggest a break; urgent has no nudge', () {
      expect(PauseRules.suggestsBreak(PauseReason.body), isTrue);
      expect(PauseRules.suggestsBreak(PauseReason.tired), isTrue);
      expect(PauseRules.suggestsBreak(PauseReason.distracted), isFalse);
      expect(PauseRules.nudge(PauseReason.urgent), isNull);
    });
    test('pause counts survive a restore', () {
      final t0 = DateTime(2026, 1, 1, 9);
      var s = SessionMachine.start(runId: 'r', title: 'T', plannedMin: 45, now: t0);
      s = SessionMachine.pause(s, t0.add(const Duration(minutes: 5)));
      s = SessionMachine.resume(s, t0.add(const Duration(minutes: 6)));
      s = SessionMachine.pause(s, t0.add(const Duration(minutes: 7)));
      expect(s.pauseCount, 2);
      expect(SessionState.decode(s.encode()).pauseCount, 2);
      // Older saved sessions without the field restore as 0.
      final old = Map.of(s.toJson())..remove('pauseCount');
      expect(SessionState.decode(jsonEncode(old)).pauseCount, 0);
    });
  });
}
