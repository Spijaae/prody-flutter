import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/emergency.dart';
import 'package:prody/core/rules/flux.dart';
import 'package:prody/core/rules/points.dart';
import 'package:prody/core/rules/quick_add_parser.dart';

void main() {
  group('PointsRules', () {
    test('10 points per 25 minutes', () {
      expect(PointsRules.forSession(focusedMin: 25), 10);
      expect(PointsRules.forSession(focusedMin: 50), 20);
    });
    test('pro-rated and floored', () {
      expect(PointsRules.forSession(focusedMin: 45), 18);
      expect(PointsRules.forSession(focusedMin: 2), 0);
    });
    test('overtime earns 1.5x', () {
      // 25 min + 10 overtime → 10 + 4*1.5 = 16
      expect(PointsRules.forSession(focusedMin: 25, overtimeMin: 10), 16);
    });
    test('overtime is capped at 60 minutes', () {
      final capped = PointsRules.forSession(focusedMin: 0, overtimeMin: 60);
      expect(capped, 36);
      expect(PointsRules.forSession(focusedMin: 0, overtimeMin: 200), capped);
      expect(PointsRules.overtimeCapReached(60), isTrue);
      expect(PointsRules.overtimeCapReached(59), isFalse);
    });
    test('negative input counts as zero', () {
      expect(PointsRules.forSession(focusedMin: -5, overtimeMin: -5), 0);
    });
  });

  group('FluxRules', () {
    test('seed until the first completed session', () {
      expect(FluxRules.stageFor(totalFocusMin: 0, hasCompletedSession: false), FluxStage.seed);
      expect(FluxRules.stageFor(totalFocusMin: 3, hasCompletedSession: true), FluxStage.sprout);
    });
    test('thresholds at 10 h and 50 h', () {
      expect(FluxRules.stageFor(totalFocusMin: 599, hasCompletedSession: true), FluxStage.sprout);
      expect(FluxRules.stageFor(totalFocusMin: 600, hasCompletedSession: true), FluxStage.flux);
      expect(FluxRules.stageFor(totalFocusMin: 3000, hasCompletedSession: true), FluxStage.bloom);
    });
    test('Me screen example: 32 h focused → stage 3, 18 h to Bloom', () {
      const min = 32 * 60;
      expect(FluxRules.stageFor(totalFocusMin: min, hasCompletedSession: true).number, 3);
      expect(FluxRules.minutesToNext(totalFocusMin: min, hasCompletedSession: true), 18 * 60);
    });
    test('grew detects a stage change', () {
      expect(
        FluxRules.grew(beforeMin: 590, hadCompletedBefore: true, afterMin: 620, hasCompletedAfter: true),
        isTrue,
      );
      expect(
        FluxRules.grew(beforeMin: 0, hadCompletedBefore: false, afterMin: 25, hasCompletedAfter: true),
        isTrue,
      );
      expect(
        FluxRules.grew(beforeMin: 100, hadCompletedBefore: true, afterMin: 125, hasCompletedAfter: true),
        isFalse,
      );
    });
    test('progress stays within 0–1', () {
      expect(FluxRules.progressInStage(totalFocusMin: 300, hasCompletedSession: true), closeTo(0.5, 1e-9));
      expect(FluxRules.progressInStage(totalFocusMin: 9999, hasCompletedSession: true), 1.0);
    });
  });

  group('EmergencyRules', () {
    // Thursday 4 Dec 2025, 15:20 local
    final thu = DateTime(2025, 12, 4, 15, 20);

    test('week starts Monday 00:00', () {
      expect(EmergencyRules.weekStart(thu), DateTime(2025, 12, 1));
      expect(EmergencyRules.nextReset(thu), DateTime(2025, 12, 8));
    });
    test('two uses per week, old uses do not count', () {
      expect(EmergencyRules.usesLeft(thu, []), 2);
      expect(EmergencyRules.usesLeft(thu, [DateTime(2025, 12, 2, 10)]), 1);
      expect(EmergencyRules.usesLeft(thu, [DateTime(2025, 11, 30, 23, 59)]), 2);
      expect(
        EmergencyRules.usesLeft(thu, [DateTime(2025, 12, 1), DateTime(2025, 12, 3), DateTime(2025, 12, 4)]),
        0,
      );
    });
    test('typed phrases are case-insensitive and trimmed', () {
      expect(EmergencyRules.isEmergencyConfirmed('  this is an  EMERGENCY '), isTrue);
      expect(EmergencyRules.isEmergencyConfirmed('this is emergency'), isFalse);
      expect(EmergencyRules.isDeleteConfirmed('Delete Focus'), isTrue);
      expect(EmergencyRules.isDeleteConfirmed('delete'), isFalse);
    });
  });

  group('QuickAddParser', () {
    final now = DateTime(2025, 12, 4, 9, 0); // Thursday

    test('full phrase', () {
      final r = QuickAddParser.parse('tomorrow 3pm 45m p1 Design System', now);
      expect(r.title, 'Design System');
      expect(r.date, DateTime(2025, 12, 5));
      expect(r.hour, 15);
      expect(r.minute, 0);
      expect(r.durationMin, 45);
      expect(r.priority, 1);
      expect(r.startAt(now), DateTime(2025, 12, 5, 15));
    });
    test('24h time, hours duration, weekday', () {
      final r = QuickAddParser.parse('Audit report mon 14:30 1h p2', now);
      expect(r.title, 'Audit report');
      expect(r.date, DateTime(2025, 12, 8));
      expect(r.hour, 14);
      expect(r.minute, 30);
      expect(r.durationMin, 60);
      expect(r.priority, 2);
    });
    test('1h30 and 12am', () {
      final r = QuickAddParser.parse('Deep work 12am 1h30', now);
      expect(r.hour, 0);
      expect(r.durationMin, 90);
      expect(r.title, 'Deep work');
    });
    test('plain title stays plain', () {
      final r = QuickAddParser.parse('Reply to Rhea', now);
      expect(r.title, 'Reply to Rhea');
      expect(r.date, isNull);
      expect(r.priority, isNull);
      expect(r.startAt(now), isNull);
    });
  });
}
