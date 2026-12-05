import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/rules/quick_add_parser.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../data/providers.dart';
import '../today/setup_service.dart';

Future<void> showQuickAdd(BuildContext context, WidgetRef ref, {DateTime? defaultDate}) =>
    showPSheet<void>(context, (_) => QuickAddSheet(defaultDate: defaultDate));

/// B3: natural-language quick add. Every understood token becomes a chip the user can fix.
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.defaultDate});
  final DateTime? defaultDate;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _c = TextEditingController();

  // Manual overrides from chip taps (null = use parsed value).
  DateTime? _date;
  bool _dateCleared = false;
  TimeOfDay? _time;
  bool _timeCleared = false;
  int? _duration;
  int? _priority;
  bool? _focus;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  QuickAddResult get _parsed => QuickAddParser.parse(_c.text, DateTime.now());

  DateTime? get _effDate {
    if (_dateCleared) return null;
    return _date ?? _parsed.date ?? widget.defaultDate ?? (_effTime != null ? _today : _today);
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  TimeOfDay? get _effTime {
    if (_timeCleared) return null;
    if (_time != null) return _time;
    final p = _parsed;
    return p.hour == null ? null : TimeOfDay(hour: p.hour!, minute: p.minute ?? 0);
  }

  int? get _effDuration => _duration ?? _parsed.durationMin;
  int get _effPriority => _priority ?? _parsed.priority ?? 4;
  bool get _effFocus => _focus ?? (_effDuration != null || _effTime != null);

  Future<void> _save() async {
    final title = _parsed.title.trim();
    if (title.isEmpty) return;
    final d = _effDate;
    final t = _effTime;
    final start = (d != null && t != null) ? DateTime(d.year, d.month, d.day, t.hour, t.minute) : null;
    await ref.read(tasksRepoProvider).add(
          title: title,
          priority: _effPriority,
          date: d,
          startAt: start,
          durationMin: _effFocus ? (_effDuration ?? 45) : _effDuration,
          focusable: _effFocus,
        );
    await ref.read(setupCheckerProvider).check();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = _parsed;
    final date = _effDate;
    final time = _effTime;
    final dur = _effDuration;
    final pr = _effPriority;
    final prColor = PColors.priority(pr);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _c,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: PText.title2.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              hintText: 'Call bank tomorrow 5pm p2',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 8),
          Text('Understood as', style: PText.micro.copyWith(color: PColors.sub)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(
                icon: PIcons.calendar,
                label: date == null ? 'No date' : Fmt.relDay(date, DateTime.now()),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date ?? _today,
                    firstDate: _today.subtract(const Duration(days: 365)),
                    lastDate: _today.add(const Duration(days: 730)),
                  );
                  if (picked != null) {
                    setState(() {
                      _date = picked;
                      _dateCleared = false;
                    });
                  }
                },
                onClear: date == null ? null : () => setState(() => _dateCleared = true),
              ),
              _Chip(
                icon: PIcons.clock,
                label: time == null ? 'Any time' : Fmt.hmOfMinute(time.hour * 60 + time.minute),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: time ?? TimeOfDay.now(),
                    builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
                  );
                  if (picked != null) {
                    setState(() {
                      _time = picked;
                      _timeCleared = false;
                    });
                  }
                },
                onClear: time == null ? null : () => setState(() => _timeCleared = true),
              ),
              PopupMenuButton<int>(
                tooltip: 'Priority',
                onSelected: (v) => setState(() => _priority = v),
                itemBuilder: (_) => [
                  for (var i = 1; i <= 4; i++) PopupMenuItem(value: i, child: Text('P$i · ${PColors.priorityWord(i)}')),
                ],
                child: _ChipBody(
                  icon: PIcons.flag,
                  label: 'P$pr · ${PColors.priorityWord(pr)}',
                  color: pr == 4 ? PColors.sub : prColor,
                  bg: PColors.priorityTint(pr),
                ),
              ),
              PopupMenuButton<int>(
                tooltip: 'Focus length',
                onSelected: (v) => setState(() {
                  _duration = v == 0 ? null : v;
                  _focus = v != 0;
                }),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 0, child: Text('No focus')),
                  for (final m in const [10, 15, 25, 30, 45, 60, 90, 120]) PopupMenuItem(value: m, child: Text(Fmt.duration(m))),
                ],
                child: _effFocus
                    ? _ChipBody(icon: PIcons.timer, label: 'Focus · ${Fmt.duration(dur ?? 45)}', color: PColors.navy, bg: PColors.pBlue)
                    : const _ChipBody(icon: PIcons.timer, label: 'Add focus', color: PColors.navy, bg: PColors.card, border: true),
              ),
            ],
          ),
          if (p.title.isEmpty && _c.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Add a few words for the title.', style: PText.micro.copyWith(color: PColors.red)),
            ),
          const SizedBox(height: 20),
          PrimaryButton(label: 'Add task', onPressed: p.title.trim().isEmpty ? null : _save, height: 52),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.onTap, this.onClear});
  final PIcons icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        onLongPress: onClear,
        borderRadius: BorderRadius.circular(16),
        child: _ChipBody(icon: icon, label: label, color: PColors.navy, bg: PColors.pBlue),
      );
}

class _ChipBody extends StatelessWidget {
  const _ChipBody({required this.icon, required this.label, required this.color, required this.bg, this.border = false});
  final PIcons icon;
  final String label;
  final Color color;
  final Color bg;
  final bool border;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: border ? Border.all(color: PColors.line) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PIcon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(label, style: PText.caption.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      );
}
