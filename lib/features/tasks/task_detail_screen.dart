import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/sky.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../data/repos.dart';
import '../focus/start_focus.dart';

/// B4: facts card, steps card, "Start focus · 45 min". Delete lives in the ··· menu.
class TaskDetailScreen extends ConsumerWidget {
  const TaskDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(taskProvider(id));
    return Scaffold(
      backgroundColor: PColors.bg,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text("Couldn't load this task: $e")),
        data: (t) => t == null ? _Gone(onBack: () => _back(context)) : _Body(data: t, onBack: () => _back(context)),
      ),
    );
  }

  static void _back(BuildContext context) => context.canPop() ? context.pop() : context.go('/tasks');
}

class _Gone extends StatelessWidget {
  const _Gone({required this.onBack});
  final VoidCallback onBack;
  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('This task was deleted.', style: PText.body.copyWith(color: PColors.sub)),
            const SizedBox(height: 12),
            PTextButton(label: 'Back to tasks', onPressed: onBack),
          ],
        ),
      );
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.data, required this.onBack});
  final TaskWithSteps data;
  final VoidCallback onBack;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  final _stepC = TextEditingController();
  bool _addingStep = false;

  @override
  void dispose() {
    _stepC.dispose();
    super.dispose();
  }

  TaskRow get t => widget.data.task;
  TasksRepo get repo => ref.read(tasksRepoProvider);

  Future<void> _rename() async {
    final c = TextEditingController(text: t.title);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename task'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Title'), onSubmitted: (s) => Navigator.pop(ctx, s)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (v != null && v.trim().isNotEmpty) await repo.updateTask(t.id, TasksCompanion(title: Value(v.trim())));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this task?'),
        content: Text('"${t.title}" and its steps will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: PColors.red))),
        ],
      ),
    );
    if (ok == true) {
      await repo.delete(t.id);
      widget.onBack();
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(context: context, initialDate: t.date ?? today, firstDate: today.subtract(const Duration(days: 365)), lastDate: today.add(const Duration(days: 730)));
    if (d == null) return;
    final s = t.startAt;
    await repo.updateTask(
      t.id,
      TasksCompanion(date: Value(d), startAt: Value(s == null ? null : DateTime(d.year, d.month, d.day, s.hour, s.minute))),
    );
  }

  Future<void> _pickTime() async {
    final s = t.startAt;
    final picked = await showTimePicker(
      context: context,
      initialTime: s == null ? TimeOfDay.now() : TimeOfDay.fromDateTime(s),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked == null) return;
    final n = DateTime.now();
    final d = t.date ?? DateTime(n.year, n.month, n.day);
    await repo.updateTask(t.id, TasksCompanion(date: Value(d), startAt: Value(DateTime(d.year, d.month, d.day, picked.hour, picked.minute))));
  }

  Future<void> _pickFocus() async {
    final v = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('No focus'), onTap: () => Navigator.pop(ctx, 0)),
            for (final m in const [15, 25, 30, 45, 60, 90, 120]) ListTile(title: Text(Fmt.duration(m)), onTap: () => Navigator.pop(ctx, m)),
          ],
        ),
      ),
    );
    if (v == null) return;
    await repo.updateTask(t.id, TasksCompanion(focusable: Value(v != 0), durationMin: Value(v == 0 ? null : v)));
  }

  Future<void> _addStep() async {
    final s = _stepC.text.trim();
    if (s.isEmpty) {
      setState(() => _addingStep = false);
      return;
    }
    await repo.addStep(t.id, s);
    _stepC.clear();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final steps = widget.data.steps;
    final done = steps.where((s) => s.doneAt != null).length;
    final settings = ref.watch(appSettingsProvider);
    final focusMin = t.durationMin ?? settings.defaultFocusMin;
    final s = t.startAt;
    final now = DateTime.now();
    String due;
    if (t.date == null) {
      due = 'No date';
    } else {
      due = 'Due ${Fmt.relDay(t.date!, now).toLowerCase()}${s != null ? ', ${Fmt.hm(s)}' : ''}';
    }

    return Stack(
      children: [
        Positioned(left: 0, right: 0, top: 0, child: SkyHeader(height: 240 + top, showSun: false)),
        PhoneColumn(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, top + 12, 20, 24),
                  children: [
                    Row(
                      children: [
                        _GlassButton(tooltip: 'Back', onPressed: widget.onBack, child: const PIcon(PIcons.chevL, size: 20, color: PColors.navy)),
                        const Spacer(),
                        PopupMenuButton<String>(
                          tooltip: 'More',
                          onSelected: (v) => switch (v) {
                            'rename' => _rename(),
                            'tomorrow' => repo.moveToTomorrow(t.id),
                            'delete' => _delete(),
                            _ => null,
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'rename', child: Text('Rename')),
                            PopupMenuItem(value: 'tomorrow', child: Text('Move to tomorrow')),
                            PopupMenuItem(value: 'delete', child: Text('Delete task', style: TextStyle(color: PColors.red))),
                          ],
                          child: const _GlassBody(child: PIcon(PIcons.more, size: 20, color: PColors.navy)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 48),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(width: 5, decoration: BoxDecoration(color: PColors.priority(t.priority), borderRadius: BorderRadius.circular(3))),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: _rename,
                              child: Text(
                                t.title,
                                style: PText.title1.copyWith(
                                  fontSize: 26,
                                  height: 32 / 26,
                                  color: PColors.ink,
                                  decoration: t.doneAt != null ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Center(child: DoneCircle(done: t.doneAt != null, onChanged: (v) => repo.setDone(t.id, v), color: PColors.priority(t.priority), size: 28)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        PopupMenuButton<int>(
                          tooltip: 'Priority',
                          onSelected: (v) => repo.updateTask(t.id, TasksCompanion(priority: Value(v))),
                          itemBuilder: (_) => [for (var i = 1; i <= 4; i++) PopupMenuItem(value: i, child: Text('P$i · ${PColors.priorityWord(i)}'))],
                          child: PriorityChip(t.priority, showWord: true),
                        ),
                        const SizedBox(width: 10),
                        Flexible(child: Text(due, style: PText.caption.copyWith(color: PColors.body), overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _InfoCard(
                      rows: [
                        (PIcons.clock, 'Scheduled', s == null ? 'Any time' : '${Fmt.hm(s)}${t.durationMin != null ? ' – ${Fmt.hm(s.add(Duration(minutes: t.durationMin!)))}' : ''}', _pickTime),
                        (PIcons.timer, 'Focus planned', t.focusable ? Fmt.duration(focusMin) : 'None', _pickFocus),
                        (PIcons.calendar, 'Date', t.date == null ? 'No date' : Fmt.weekdayDayMonth(t.date!), _pickDate),
                      ],
                    ),
                    const SizedBox(height: 16),
                    PCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Steps', style: PText.headline.copyWith(color: PColors.ink)),
                              const Spacer(),
                              if (steps.isNotEmpty) Text('$done of ${steps.length}', style: PText.caption.copyWith(color: PColors.sub)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          for (final st in steps)
                            Dismissible(
                              key: ValueKey(st.id),
                              direction: DismissDirection.endToStart,
                              background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 12), child: const PIcon(PIcons.close, size: 18, color: PColors.red)),
                              onDismissed: (_) => repo.deleteStep(st.id),
                              child: _StepRow(step: st, onChanged: (v) => repo.setStepDone(st.id, v)),
                            ),
                          if (_addingStep)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: TextField(
                                controller: _stepC,
                                autofocus: true,
                                decoration: const InputDecoration(hintText: 'New step', isDense: true),
                                onSubmitted: (_) => _addStep(),
                                onTapOutside: (_) => _addStep(),
                              ),
                            ),
                          TextButton.icon(
                            onPressed: () => setState(() => _addingStep = true),
                            icon: const PIcon(PIcons.plus, size: 18, color: PColors.navy),
                            label: Text('Add step', style: PText.bodyStrong.copyWith(color: PColors.navy)),
                            style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: EdgeInsets.zero),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.paddingOf(context).bottom),
                child: PrimaryButton(
                  label: t.doneAt != null ? 'Done · nice work' : 'Start focus · ${Fmt.duration(focusMin)}',
                  icon: const PIcon(PIcons.timer, size: 20, color: PColors.onNight),
                  onPressed: t.doneAt != null ? null : () => startTaskFocus(context, ref, t),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GlassBody extends StatelessWidget {
  const _GlassBody({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.8), shape: BoxShape.circle),
        alignment: Alignment.center,
        child: child,
      );
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.child, required this.tooltip, required this.onPressed});
  final Widget child;
  final String tooltip;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: InkResponse(onTap: onPressed, radius: 24, child: _GlassBody(child: child)),
        ),
      );
}

typedef _InfoRow = (PIcons icon, String label, String value, VoidCallback onTap);

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});
  final List<_InfoRow> rows;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: PColors.card, borderRadius: BorderRadius.circular(PRadius.r24), border: Border.all(color: PColors.line)),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: PColors.line),
              InkWell(
                onTap: rows[i].$4,
                borderRadius: BorderRadius.circular(PRadius.r24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        PIcon(rows[i].$1, size: 20, color: PColors.navy),
                        const SizedBox(width: 12),
                        Expanded(child: Text(rows[i].$2, style: PText.body.copyWith(color: PColors.body))),
                        Text(rows[i].$3, style: PText.bodyStrong.copyWith(color: PColors.ink)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.onChanged});
  final StepRow step;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final done = step.doneAt != null;
    return Semantics(
      checked: done,
      label: step.title,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!done),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              AnimatedContainer(
                duration: PMotion.state,
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: done ? PColors.green : PColors.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: done ? PColors.green : PColors.line, width: 2),
                ),
                alignment: Alignment.center,
                child: done ? const PIcon(PIcons.check, size: 14, color: PColors.onNight) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  step.title,
                  style: PText.body.copyWith(color: done ? PColors.sub : PColors.ink, decoration: done ? TextDecoration.lineThrough : null),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
