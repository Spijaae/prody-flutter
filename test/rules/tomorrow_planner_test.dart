import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/tomorrow_planner.dart';

// Monday 1 Dec 2025, 20:00; tomorrow is Tuesday.
final now = DateTime(2025, 12, 1, 20);
final today = DateTime(2025, 12, 1);
DateTime day(int offset) => DateTime(2025, 12, 1 + offset);

PlanTask task(String id, String title, {int p = 3, int dayOffset = 0, bool done = false, int? min, int steps = 0, int stepsDone = 0, String? next, int focused = 0}) =>
    PlanTask(
      id: id,
      title: title,
      priority: p,
      date: day(dayOffset),
      doneAt: done ? day(dayOffset).add(const Duration(hours: 12)) : null,
      durationMin: min,
      stepsTotal: steps,
      stepsDone: stepsDone,
      nextStep: next,
      focusedMinToday: focused,
    );

void main() {
  group('TomorrowPlanner', () {
    test('carries over open tasks, started and urgent ones ticked', () {
      final plan = TomorrowPlanner.suggest(now: now, tasks: [
        task('a', 'Design tokens', p: 3, min: 60, steps: 4, stepsDone: 2, next: 'Colours'),
        task('b', 'Pay rent', p: 1),
        task('c', 'Read article', p: 4),
      ]);
      final byId = {for (final s in plan.items) s.taskId: s};
      expect(byId['a']!.reason, '2 of 4 steps done · next: Colours');
      expect(byId['a']!.durationMin, 30, reason: 'half the steps left → half the time');
      expect(byId['a']!.selected, isTrue);
      expect(byId['b']!.selected, isTrue);
      expect(byId['c']!.selected, isFalse);
      expect(byId['c']!.reason, 'Not done today');
      expect(plan.items.map((s) => s.taskId), ['b', 'a', 'c'], reason: 'P1 first, then started work');
    });

    test('overdue tasks say for how long', () {
      final plan = TomorrowPlanner.suggest(now: now, tasks: [task('o', 'Tax form', p: 2, dayOffset: -3)]);
      expect(plan.items.single.kind, SuggestionKind.overdue);
      expect(plan.items.single.reason, 'Overdue by 3 days');
    });

    test('skips what is already planned for tomorrow', () {
      final plan = TomorrowPlanner.suggest(now: now, tasks: [
        task('a', 'Write report'),
        task('b', 'write  report', dayOffset: 1),
      ]);
      expect(plan.items, isEmpty);
    });

    test('weekday habits and daily habits', () {
      final plan = TomorrowPlanner.suggest(now: now, tasks: [
        // Gym on the last two Tuesdays.
        task('g1', 'Gym', dayOffset: -6, done: true, min: 60),
        task('g2', 'Gym', dayOffset: -13, done: true, min: 60),
        // Journal 5 of the last 7 days.
        for (final d in [0, -1, -2, -4, -5]) task('j$d', 'Journal', dayOffset: d, done: true, min: 10),
      ]);
      final gym = plan.items.firstWhere((s) => s.title == 'Gym');
      expect(gym.reason, 'You usually do this on Tuesdays');
      expect(gym.selected, isFalse);
      final journal = plan.items.firstWhere((s) => s.title == 'Journal');
      expect(journal.reason, "You've done this 5 of the last 7 days");
      expect(journal.selected, isTrue);
    });

    test('follow-ups after work finished today', () {
      expect(TomorrowPlanner.followUpOf('Draft launch email'), 'Review launch email');
      expect(TomorrowPlanner.followUpOf('Meeting with design team'), 'Send follow-up to design team');
      expect(TomorrowPlanner.followUpOf('Call Rhea'), 'Send follow-up to Rhea');
      expect(TomorrowPlanner.followUpOf('Groceries'), isNull);
      expect(TomorrowPlanner.followUpOf('Draft'), isNull);
      final plan = TomorrowPlanner.suggest(now: now, tasks: [task('d', 'Draft launch email', done: true)]);
      expect(plan.items.single.title, 'Review launch email');
      expect(plan.items.single.taskId, isNull);
      expect(plan.items.single.reason, 'Follows "Draft launch email", done today');
    });

    test('ticked items fit a usual day', () {
      final focus = {for (var i = 1; i <= 5; i++) day(-i): 90};
      final plan = TomorrowPlanner.suggest(now: now, focusByDay: focus, tasks: [
        task('a', 'A', p: 1, min: 60),
        task('b', 'B', p: 1, min: 60),
        task('c', 'C', p: 2, min: 60),
      ]);
      expect(plan.usualFocusMin, 90);
      expect(plan.items.where((s) => s.selected).length, 1);
      expect(plan.plannedMin(), 60);
    });

    test('rest day: suggests but ticks nothing', () {
      final plan = TomorrowPlanner.suggest(now: now, tomorrowIsRestDay: true, tasks: [task('b', 'Pay rent', p: 1)]);
      expect(plan.restDay, isTrue);
      expect(plan.items.single.selected, isFalse);
    });

    test('at most six suggestions', () {
      final plan = TomorrowPlanner.suggest(now: now, tasks: [for (var i = 0; i < 10; i++) task('$i', 'T$i')]);
      expect(plan.items.length, TomorrowPlanner.maxItems);
    });

    test('usual focus ignores today and empty days', () {
      expect(TomorrowPlanner.usualFocus(today, {today: 300, day(-1): 60, day(-2): 0, day(-3): 120, day(-20): 500}), 90);
      expect(TomorrowPlanner.usualFocus(today, {}), 0);
    });
  });
}
