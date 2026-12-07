import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/task_reminders.dart';

String hm(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  final now = DateTime(2026, 12, 7, 9, 0);

  List<PlannedReminder> plan(List<ReminderTask> tasks, {int lead = 5}) =>
      TaskReminderRules.plan(tasks: tasks, now: now, leadMin: lead, hm: hm);

  test('a timed task is reminded lead minutes before it starts', () {
    final r = plan([ReminderTask(id: 'a', title: 'Write report', startAt: DateTime(2026, 12, 7, 10, 0), durationMin: 30)]).single;
    expect(r.at, DateTime(2026, 12, 7, 9, 55));
    expect(r.title, 'Write report in 5 min');
    expect(r.body, '10:00–10:30 · Tap to start focusing.');
    expect(r.payload, 'task:a');
    expect(TaskReminderRules.isTaskReminderId(r.id), isTrue);
  });

  test('inside the lead window, or with no lead, it fires at the start', () {
    final soon = plan([ReminderTask(id: 'a', title: 'Call', startAt: DateTime(2026, 12, 7, 9, 3), focusable: false)]).single;
    expect(soon.at, DateTime(2026, 12, 7, 9, 3));
    expect(soon.title, 'Time for Call');
    expect(soon.body, '9:03 · Tap to open it.');
    final noLead = plan([ReminderTask(id: 'b', title: 'Gym', startAt: DateTime(2026, 12, 7, 18))], lead: 0).single;
    expect(noLead.at, DateTime(2026, 12, 7, 18));
  });

  test('done, untimed, past and far-off tasks get none', () {
    expect(
      plan([
        ReminderTask(id: 'done', title: 'x', startAt: DateTime(2026, 12, 7, 11), done: true),
        const ReminderTask(id: 'untimed', title: 'x'),
        ReminderTask(id: 'past', title: 'x', startAt: DateTime(2026, 12, 7, 8)),
        ReminderTask(id: 'far', title: 'x', startAt: DateTime(2026, 12, 20, 8)),
      ]),
      isEmpty,
    );
  });

  test('ids are stable and change with the start time', () {
    final t = DateTime(2026, 12, 7, 10);
    expect(TaskReminderRules.idFor('a', t), TaskReminderRules.idFor('a', t));
    expect(TaskReminderRules.idFor('a', t), isNot(TaskReminderRules.idFor('a', t.add(const Duration(minutes: 15)))));
  });

  test('reminders come out in time order', () {
    final r = plan([
      ReminderTask(id: 'late', title: 'B', startAt: DateTime(2026, 12, 8, 10)),
      ReminderTask(id: 'early', title: 'A', startAt: DateTime(2026, 12, 7, 12)),
    ]);
    expect(r.map((e) => e.payload), ['task:early', 'task:late']);
  });
}
