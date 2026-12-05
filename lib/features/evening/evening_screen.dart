import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/phase.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/flux.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/sky.dart';
import '../../data/db.dart';
import '../../data/providers.dart';

/// E1: focused time, tasks done, move unfinished to tomorrow, optional line, "Wrap up the day".
class EveningScreen extends ConsumerStatefulWidget {
  const EveningScreen({super.key});

  @override
  ConsumerState<EveningScreen> createState() => _EveningScreenState();
}

class _EveningScreenState extends ConsumerState<EveningScreen> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final runs = ref.watch(allRunsProvider).value ?? const <SessionRunRow>[];
    final tasks = ref.watch(todayTasksProvider).value ?? const <TaskRow>[];
    final mins = runs
            .where((r) => !r.startedAt.isBefore(today) && r.startedAt.isBefore(tomorrow))
            .fold<int>(0, (a, r) => a + r.focusedSec + r.overtimeSec) ~/
        60;
    final done = tasks.where((t) => t.doneAt != null).length;
    final open = tasks.where((t) => t.doneAt == null).toList();
    final repo = ref.read(tasksRepoProvider);

    return Scaffold(
      body: SkyBackground(
        phase: SkyPhase.night,
        clouds: false,
        child: SafeArea(
          child: PhoneColumn(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: RoundIconButton(
                    tooltip: 'Back',
                    night: true,
                    size: 44,
                    onPressed: () => context.canPop() ? context.pop() : context.go('/today'),
                    child: const PIcon(PIcons.chevL, size: 20, color: PColors.onNight),
                  ),
                ),
                const SizedBox(height: 8),
                const Center(child: FluxArt(mood: FluxMood.sleepy, width: 150, bob: true)),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text('How did today go?',
                      style: PText.title1.copyWith(fontSize: 28, color: PColors.onNight), textAlign: TextAlign.center),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    InlineStat(value: Fmt.total(mins), label: 'focused', color: PColors.onNight, night: true),
                    InlineStat(value: '$done', label: 'tasks done', color: PColors.onNight, night: true),
                  ],
                ),
                const SizedBox(height: 24),
                if (open.isNotEmpty) ...[
                  Text('Still open', style: PText.headline.copyWith(color: PColors.onNight)),
                  const SizedBox(height: 8),
                  for (final t in open)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Glass(
                        night: true,
                        radius: 16,
                        shadow: false,
                        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                        child: Row(
                          children: [
                            Expanded(child: Text(t.title, style: PText.body.copyWith(color: PColors.onNight))),
                            TextButton(
                              onPressed: () => repo.moveToTomorrow(t.id),
                              style: TextButton.styleFrom(foregroundColor: PColors.onNight, minimumSize: const Size(44, 44)),
                              child: const Text('Tomorrow'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (open.length > 1)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () async {
                          for (final t in open) {
                            await repo.moveToTomorrow(t.id);
                          }
                        },
                        style: TextButton.styleFrom(foregroundColor: PColors.onNightSub),
                        child: const Text('Move all to tomorrow'),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _note,
                  maxLines: 2,
                  style: PText.body.copyWith(color: PColors.onNight),
                  decoration: InputDecoration(
                    labelText: 'One line about today (optional)',
                    labelStyle: PText.body.copyWith(color: PColors.onNightSub),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                const SizedBox(height: 24),
                PrimaryButton.onNight(
                  label: 'Wrap up the day',
                  onPressed: () async {
                    await ref.read(sessionsRepoProvider).wrapDay(today, _note.text.trim().isEmpty ? null : _note.text.trim());
                    if (context.mounted) context.go('/today');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
