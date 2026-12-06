import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/emergency.dart';
import '../../core/rules/schedule_rules.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../session/session_controller.dart';
import '../today/setup_service.dart';
import 'schedule_service.dart';

/// D1 schedule a session (new or edit) + D7 delete with typed "delete focus".
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key, this.id});
  final String? id;

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  final _name = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'work';
  int _start = 9 * 60;
  int _duration = 45;
  int _weekdays = 0x1F; // Mon–Fri
  String? _blockListId;
  int _lead = 5;
  bool _enabled = true;
  bool _loaded = false;
  DateTime? _createdAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await ref.read(settingsRepoProvider).get();
    _lead = settings.reminderLeadMin;
    if (widget.id != null) {
      final s = await ref.read(schedulesRepoProvider).getOne(widget.id!);
      if (s != null) {
        _name.text = s.name;
        _note.text = s.note ?? '';
        _kind = s.kind;
        _start = s.startMinuteOfDay;
        _duration = s.durationMin;
        _weekdays = s.weekdays;
        _blockListId = s.blockListId;
        _lead = s.reminderLeadMin;
        _enabled = s.enabled;
        _createdAt = s.createdAt;
      }
    } else {
      _name.text = 'Deep work';
    }
    _blockListId ??= (await ref.read(blockListsRepoProvider).getDefault())?.list.id;
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim().isEmpty ? 'Focus' : _name.text.trim();
    await ref.read(schedulesRepoProvider).upsert(SchedulesCompanion(
          id: widget.id == null ? const Value.absent() : Value(widget.id!),
          name: Value(name),
          kind: Value(_kind),
          startMinuteOfDay: Value(_start),
          durationMin: Value(_duration),
          weekdays: Value(_weekdays),
          blockListId: Value(_blockListId),
          reminderLeadMin: Value(_lead),
          note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
          enabled: Value(_enabled),
          createdAt: Value(_createdAt ?? DateTime.now()),
        ));
    await ref.read(scheduleServiceProvider).sync();
    await ref.read(setupCheckerProvider).check();
    if (mounted) _back();
  }

  void _back() => context.canPop() ? context.pop() : context.go('/focus');

  Future<void> _delete() async {
    final ok = await showPSheet<bool>(
      context,
      (_) => ConfirmTypedSheet(
        title: 'Delete "${_name.text}"?',
        body: Text(
          'Future sessions on this schedule stop. Your history, points and Flux stay.',
          style: PText.body.copyWith(color: PColors.body),
        ),
        phrase: EmergencyRules.deletePhrase,
        confirmLabel: 'Delete schedule',
      ),
    );
    if (ok != true) return;
    await ref.read(schedulesRepoProvider).delete(widget.id!);
    await ref.read(scheduleServiceProvider).sync();
    if (mounted) _back();
  }

  @override
  Widget build(BuildContext context) {
    final lists = ref.watch(blockListsProvider).value ?? const [];
    final active = ref.watch(sessionProvider);
    final runningThis = active != null && widget.id != null && active.scheduleId == widget.id;
    final end = _start + _duration;

    return PlanningScaffold(
      skyHeight: 230,
      sheetTop: 170,
      showSun: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: RoundIconButton(
                tooltip: 'Back', size: 44, onPressed: _back, child: const PIcon(PIcons.chevL, size: 20, color: PColors.navy)),
          ),
          ScreenTitle(widget.id == null ? 'Schedule a session' : 'Edit session'),
        ],
      ),
      bottom: PrimaryButton(label: widget.id == null ? 'Schedule' : 'Save changes', onPressed: _loaded ? _save : null),
      children: !_loaded
          ? const [Center(child: CircularProgressIndicator())]
          : [
              TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  textCapitalization: TextCapitalization.sentences),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: ChoicePill(label: 'Work', selected: _kind == 'work', onTap: () => setState(() => _kind = 'work'))),
                  const SizedBox(width: 8),
                  Expanded(
                      child: ChoicePill(label: 'Personal', selected: _kind == 'personal', onTap: () => setState(() => _kind = 'personal'))),
                ],
              ),
              const SizedBox(height: 20),
              const SectionHeader('When'),
              _Card(
                children: [
                  _Row(
                    icon: PIcons.clock,
                    label: 'Starts',
                    value: '${Fmt.hmOfMinute(_start)} – ${Fmt.hmOfMinute(end % 1440)}',
                    onTap: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: _start ~/ 60, minute: _start % 60),
                        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
                      );
                      if (t != null) setState(() => _start = t.hour * 60 + t.minute);
                    },
                  ),
                  _Row(
                    icon: PIcons.timer,
                    label: 'Length',
                    value: Fmt.duration(_duration),
                    onTap: () async {
                      final v = await _pick(context, 'Length', const [25, 30, 45, 60, 90, 120, 180], Fmt.duration, _duration);
                      if (v != null) setState(() => _duration = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var d = 0; d < 7; d++) ...[
                    Expanded(
                      child: Semantics(
                        label: Fmt.weekdayNames[d],
                        selected: _weekdays & ScheduleRules.bitFor(d + 1) != 0,
                        button: true,
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            final b = ScheduleRules.bitFor(d + 1);
                            final next = _weekdays ^ b;
                            if (next != 0) _weekdays = next;
                          }),
                          child: AnimatedContainer(
                            duration: PMotion.state,
                            height: 44,
                            decoration: BoxDecoration(
                              color: _weekdays & ScheduleRules.bitFor(d + 1) != 0 ? PColors.navy : PColors.card,
                              shape: BoxShape.circle,
                              border: Border.all(color: _weekdays & ScheduleRules.bitFor(d + 1) != 0 ? PColors.navy : PColors.line),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              Fmt.weekdayLetters[d],
                              style: PText.bodyStrong
                                  .copyWith(color: _weekdays & ScheduleRules.bitFor(d + 1) != 0 ? PColors.onNight : PColors.ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (d < 6) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              const SectionHeader('During the session'),
              _Card(
                children: [
                  _Row(
                    icon: PIcons.shield,
                    label: 'Block list',
                    value: lists.where((l) => l.list.id == _blockListId).firstOrNull?.list.name ?? 'None',
                    onTap: () async {
                      if (lists.isEmpty) {
                        final id = await ref.read(blockListsRepoProvider).ensureDefault();
                        setState(() => _blockListId = id);
                        if (context.mounted) await context.push('/blocklists/$id');
                        return;
                      }
                      final v = await showModalBottomSheet<String>(
                        context: context,
                        useRootNavigator: true,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final l in lists)
                                ListTile(
                                    title: Text(l.list.name),
                                    subtitle: Text('${l.count} items'),
                                    onTap: () => Navigator.pop(ctx, l.list.id)),
                            ],
                          ),
                        ),
                      );
                      if (v != null) setState(() => _blockListId = v);
                    },
                  ),
                  _Row(
                    icon: PIcons.bell,
                    label: 'Heads-up',
                    value: _lead == 0 ? 'At start' : '$_lead min before',
                    onTap: () async {
                      final v = await _pick(context, 'Heads-up', const [0, 5, 10, 15], (m) => m == 0 ? 'At start' : '$m min before', _lead);
                      if (v != null) setState(() => _lead = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Note to self', hintText: 'Shown when you try to open a blocked app'),
              ),
              if (widget.id != null) ...[
                const SizedBox(height: 12),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                    title: Text('Repeat this session', style: PText.bodyStrong.copyWith(color: PColors.ink)),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(height: 8),
                PTextButton(label: 'Delete session', color: PColors.red, onPressed: runningThis ? null : _delete),
                if (runningThis) Text("You can't delete it while it's running.", style: PText.micro.copyWith(color: PColors.sub)),
              ],
            ],
    );
  }

  Future<int?> _pick(BuildContext context, String title, List<int> values, String Function(int) label, int current) =>
      showModalBottomSheet<int>(
        context: context,
        useRootNavigator: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(padding: const EdgeInsets.all(16), child: Text(title, style: PText.headline)),
              for (final v in values)
                ListTile(
                  title: Text(label(v)),
                  trailing: v == current ? const PIcon(PIcons.check, size: 18, color: PColors.navy) : null,
                  onTap: () => Navigator.pop(ctx, v),
                ),
            ],
          ),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration:
            BoxDecoration(color: PColors.card, borderRadius: BorderRadius.circular(PRadius.r24), border: Border.all(color: PColors.line)),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: PColors.line),
              children[i],
            ],
          ],
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, required this.onTap});
  final PIcons icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                PIcon(icon, size: 20, color: PColors.navy),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: PText.body.copyWith(color: PColors.body))),
                Flexible(child: Text(value, style: PText.bodyStrong.copyWith(color: PColors.ink), textAlign: TextAlign.end)),
                const SizedBox(width: 6),
                const PIcon(PIcons.chevR, size: 16, color: PColors.sub),
              ],
            ),
          ),
        ),
      );
}
