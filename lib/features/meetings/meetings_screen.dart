import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/rules/meeting_notes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/db.dart' show MeetingRow;
import '../../data/providers.dart';

/// Meeting notes list (PRD 12): one primary action, "New notes".
class MeetingsScreen extends ConsumerWidget {
  const MeetingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meetings = ref.watch(meetingsProvider).value ?? const <MeetingRow>[];
    final now = DateTime.now();
    final me = ref.watch(appSettingsProvider).name;
    return PlanningScaffold(
      skyHeight: 230,
      sheetTop: 170,
      showSun: false,
      bottomPadding: 40,
      header: _Header(title: 'Meeting notes', back: '/me'),
      children: [
        Text(
          meetings.isEmpty
              ? 'Zoom, Meet and Teams can save a transcript of a call. Open it here and Prody writes the notes on this device: '
                  'a short summary, what was decided, and action items you can add to your tasks.'
              : 'Notes are made on this device. Nothing is uploaded.',
          style: PText.body.copyWith(color: PColors.body),
        ),
        const SizedBox(height: 16),
        PrimaryButton(label: 'New notes', onPressed: () => _newNotes(context, ref)),
        const SizedBox(height: 24),
        if (meetings.isNotEmpty) ...[
          const SectionHeader('Past meetings'),
          PCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final m in meetings)
                  SettingRow(
                    icon: PIcons.chat,
                    label: m.title,
                    value: '${Fmt.relDay(m.at, now)} · ${_actionsLabel(m, me, now)}',
                    onTap: () => context.push('/meetings/${m.id}'),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String _actionsLabel(MeetingRow m, String me, DateTime now) {
    final n = MeetingNotesMaker.make(m.transcript, me: me, now: now).actions.length;
    return n == 1 ? '1 to-do' : '$n to-dos';
  }

  static Future<void> _newNotes(BuildContext context, WidgetRef ref) async {
    final id = await showPSheet<String>(context, (_) => const _NewNotesSheet());
    if (id != null && context.mounted) await context.push('/meetings/$id');
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.back, this.trailing});
  final String title;
  final String back;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: RoundIconButton(
              tooltip: 'Back',
              size: 44,
              onPressed: () => context.canPop() ? context.pop() : context.go(back),
              child: const PIcon(PIcons.chevL, size: 20, color: PColors.navy),
            ),
          ),
          ScreenTitle(title, trailing: trailing),
        ],
      );
}

/// Paste a transcript or open a file, give it a name, then see the notes.
class _NewNotesSheet extends ConsumerStatefulWidget {
  const _NewNotesSheet();

  @override
  ConsumerState<_NewNotesSheet> createState() => _NewNotesSheetState();
}

class _NewNotesSheetState extends ConsumerState<_NewNotesSheet> {
  final _title = TextEditingController(text: 'Meeting · ${Fmt.dayMonth(DateTime.now())}');
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Transcript', extensions: ['txt', 'vtt', 'srt'], mimeTypes: ['text/plain', 'text/vtt']),
    ]);
    if (f == null) return;
    final raw = utf8.decode(await f.readAsBytes(), allowMalformed: true);
    setState(() {
      _text.text = raw;
      final name = f.name.replaceAll(RegExp(r'\.(txt|vtt|srt)$', caseSensitive: false), '').replaceAll(RegExp(r'[_-]+'), ' ').trim();
      if (name.isNotEmpty) _title.text = name;
      _error = null;
    });
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (MeetingNotesMaker.parse(text).isEmpty) {
      setState(() => _error = 'Paste the transcript, or open its file.');
      return;
    }
    final title = _title.text.trim().isEmpty ? 'Meeting' : _title.text.trim();
    final id = await ref.read(meetingsRepoProvider).add(title: title, at: DateTime.now(), transcript: text);
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New meeting notes', style: PText.headline.copyWith(color: PColors.ink), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              minLines: 5,
              maxLines: 10,
              decoration: InputDecoration(
                labelText: 'Transcript',
                hintText: 'Rhea: Let\'s go with the blue theme.\nAkash: I\'ll update the tokens by Friday.',
                alignLabelWithHint: true,
                errorText: _error,
              ),
            ),
            Align(
                alignment: Alignment.centerLeft, child: PTextButton(label: 'Open a transcript file (.txt, .vtt, .srt)', onPressed: _open)),
            const SizedBox(height: 8),
            PrimaryButton(label: 'Make notes', onPressed: _save),
          ],
        ),
      );
}

/// One meeting: summary, decisions, action items with ticks → tasks, and the transcript.
class MeetingScreen extends ConsumerStatefulWidget {
  const MeetingScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends ConsumerState<MeetingScreen> {
  Set<int>? _picked;

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(meetingProvider(widget.id)).value;
    final me = ref.watch(appSettingsProvider).name;
    final now = DateTime.now();
    if (m == null) {
      return PlanningScaffold(
        skyHeight: 230,
        sheetTop: 170,
        showSun: false,
        header: const _Header(title: 'Meeting', back: '/meetings'),
        children: const [],
      );
    }
    final notes = MeetingNotesMaker.make(m.transcript, me: me, now: m.at);
    final added = (jsonDecode(m.addedJson) as List).cast<String>().toSet();
    // Your own items start ticked; the rest are there if you want them.
    _picked ??= {
      for (var i = 0; i < notes.actions.length; i++)
        if (notes.actions[i].mine && !added.contains(notes.actions[i].title)) i,
    };
    final picks = [
      for (final i in _picked!)
        if (i < notes.actions.length && !added.contains(notes.actions[i].title)) notes.actions[i]
    ];
    final who = notes.speakers.entries.take(4).map((e) => '${e.key} ${(e.value * 100).round()}%').join(' · ');

    return PlanningScaffold(
      skyHeight: 230,
      sheetTop: 170,
      showSun: false,
      bottomPadding: 40,
      header: _Header(
        title: m.title,
        back: '/meetings',
        trailing: IconButton(
          tooltip: 'Delete notes',
          icon: const PIcon(PIcons.close, size: 20, color: PColors.navy),
          onPressed: () => _delete(context, m),
        ),
      ),
      children: [
        Text(
          [Fmt.relDay(m.at, now), if (who.isNotEmpty) who, '${notes.words} words'].join(' · '),
          style: PText.caption.copyWith(color: PColors.sub),
        ),
        const SizedBox(height: 16),
        if (notes.summary.isNotEmpty) ...[
          const SectionHeader('Summary'),
          for (final s in notes.summary) _Bullet(s),
          const SizedBox(height: 16),
        ],
        if (notes.decisions.isNotEmpty) ...[
          const SectionHeader('Decided'),
          for (final s in notes.decisions) _Bullet(s),
          const SizedBox(height: 16),
        ],
        const SectionHeader('Action items'),
        if (me.trim().isEmpty && notes.speakers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Add your name in Me, and the items that are yours start ticked.', style: PText.caption.copyWith(color: PColors.sub)),
          ),
        if (notes.actions.isEmpty)
          Text('No action items found. Lines like "I\'ll send the deck by Friday" become action items.',
              style: PText.caption.copyWith(color: PColors.sub))
        else ...[
          for (var i = 0; i < notes.actions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActionRow(
                a: notes.actions[i],
                added: added.contains(notes.actions[i].title),
                on: _picked!.contains(i),
                onTap: () => setState(() => _picked!.contains(i) ? _picked!.remove(i) : _picked!.add(i)),
              ),
            ),
          const SizedBox(height: 8),
          PrimaryButton(
            label: picks.isEmpty ? 'Tick items to add them' : (picks.length == 1 ? 'Add 1 to tasks' : 'Add ${picks.length} to tasks'),
            onPressed: picks.isEmpty ? null : () => _addTasks(context, m, picks),
          ),
        ],
        const SizedBox(height: 16),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          // Its own Material, so the tile's ink isn't hidden behind the sheet's background.
          child: Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Transcript', style: PText.bodyStrong.copyWith(color: PColors.ink)),
              children: [
                SelectableText(m.transcript.trim(), style: PText.caption.copyWith(color: PColors.body)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _addTasks(BuildContext context, MeetingRow m, List<ActionItem> picks) async {
    final repo = ref.read(tasksRepoProvider);
    final today = DateTime.now();
    for (final a in picks) {
      await repo.add(
        title: a.title,
        priority: a.due != null && !a.due!.isAfter(today.add(const Duration(days: 2))) ? 2 : 3,
        date: a.due ?? today,
        note: 'From "${m.title}": ${a.sentence}',
      );
    }
    await ref.read(meetingsRepoProvider).markAdded(m.id, picks.map((a) => a.title));
    setState(() => _picked = {});
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(picks.length == 1 ? 'Added to your tasks.' : 'Added ${picks.length} to your tasks.')));
    }
  }

  Future<void> _delete(BuildContext context, MeetingRow m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${m.title}"?'),
        content: const Text('The transcript and notes go. Tasks you added stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (!(ok ?? false)) return;
    await ref.read(meetingsRepoProvider).delete(m.id);
    if (context.mounted) context.canPop() ? context.pop() : context.go('/meetings');
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 9, right: 10),
              child: Container(width: 5, height: 5, decoration: const BoxDecoration(color: PColors.navy, shape: BoxShape.circle)),
            ),
            Expanded(child: Text(text, style: PText.body.copyWith(color: PColors.ink))),
          ],
        ),
      );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.a, required this.added, required this.on, required this.onTap});
  final ActionItem a;
  final bool added;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = [
      if (a.mine) 'You' else if (a.owner != null) a.owner!,
      if (a.dueText != null) 'by ${a.dueText}',
      if (added) 'Added',
    ].join(' · ');
    return Semantics(
      checked: added || on,
      button: !added,
      label: '${a.title}. $meta',
      excludeSemantics: true,
      child: InkWell(
        onTap: added ? null : onTap,
        borderRadius: BorderRadius.circular(PRadius.r16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
          decoration: BoxDecoration(
            color: PColors.card,
            borderRadius: BorderRadius.circular(PRadius.r16),
            border: Border.all(color: PColors.line),
          ),
          child: Row(
            children: [
              SizedBox(
                width: PSpace.minTap,
                height: PSpace.minTap,
                child: Center(
                  child: AnimatedContainer(
                    duration: PMotion.state,
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: added ? PColors.green : (on ? PColors.navy : Colors.transparent),
                      border: Border.all(color: added ? PColors.green : (on ? PColors.navy : PColors.line), width: 2),
                    ),
                    child: added || on ? const Icon(Icons.check_rounded, size: 16, color: PColors.onNight) : null,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.title, style: PText.body.copyWith(color: added ? PColors.sub : PColors.ink)),
                    if (meta.isNotEmpty) Text(meta, style: PText.caption.copyWith(color: PColors.sub)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
