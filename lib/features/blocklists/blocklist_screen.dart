import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../data/db.dart';
import '../../data/providers.dart';
import '../../platform/app_blocker.dart';
import '../../platform/categories.dart';
import '../session/session_controller.dart';
import '../today/setup_service.dart';

final _targetsProvider = StreamProvider.autoDispose.family<List<BlockTargetRow>, String>(
  (ref, id) => ref.watch(blockListsRepoProvider).watchTargets(id),
);

String get _platformKey => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows ? 'windows' : 'android';

/// D6: categories with toggles, plus individual apps picked from the device.
class BlockListScreen extends ConsumerWidget {
  const BlockListScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lists = ref.watch(blockListsProvider).value ?? const [];
    final list = lists.where((l) => l.list.id == id).firstOrNull;
    final targets = ref.watch(_targetsProvider(id)).value ?? const <BlockTargetRow>[];
    final repo = ref.read(blockListsRepoProvider);
    final onCats = targets.where((t) => t.kind == 'category').map((t) => t.value).toSet();
    final apps = targets.where((t) => t.kind == 'app' && (t.platform == _platformKey || t.platform == 'any')).toList();
    final running = ref.watch(sessionProvider) != null;

    Future<void> changed() => ref.read(setupCheckerProvider).check();

    return PlanningScaffold(
      skyHeight: 230,
      sheetTop: 170,
      showSun: false,
      bottomPadding: 40,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: RoundIconButton(
              tooltip: 'Back',
              size: 44,
              onPressed: () => context.canPop() ? context.pop() : context.go('/me'),
              child: const PIcon(PIcons.chevL, size: 20, color: PColors.navy),
            ),
          ),
          ScreenTitle(
            list?.list.name ?? 'Block list',
            trailing: IconButton(
              tooltip: 'Rename',
              icon: const PIcon(PIcons.edit, size: 20, color: PColors.navy),
              onPressed: list == null ? null : () => _rename(context, ref, list.list.name),
            ),
          ),
        ],
      ),
      children: [
        if (running)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('Changes apply from your next session.', style: PText.caption.copyWith(color: PColors.sub)),
          ),
        const SectionHeader('Categories'),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration:
              BoxDecoration(color: PColors.card, borderRadius: BorderRadius.circular(PRadius.r24), border: Border.all(color: PColors.line)),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (var i = 0; i < blockCategories.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 60, color: PColors.line),
                  SwitchListTile(
                    value: onCats.contains(blockCategories[i].key),
                    onChanged: (v) async {
                      await repo.setCategory(id, blockCategories[i].key, v);
                      await changed();
                    },
                    secondary: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: PColors.pBlue, borderRadius: BorderRadius.circular(10)),
                      alignment: Alignment.center,
                      child: PIcon(blockCategories[i].icon, size: 20, color: PColors.navy),
                    ),
                    title: Text(blockCategories[i].label, style: PText.bodyStrong.copyWith(color: PColors.ink)),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        SectionHeader('Apps', count: apps.isEmpty ? null : apps.length),
        if (apps.isEmpty) Text('Add the specific apps that pull you in.', style: PText.caption.copyWith(color: PColors.sub)),
        for (final a in apps)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const PIcon(PIcons.apps, size: 20, color: PColors.navy),
              title: Text(a.label, style: PText.body.copyWith(color: PColors.ink)),
              subtitle:
                  a.label != a.value ? Text(a.value, style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub)) : null,
              trailing: IconButton(
                tooltip: 'Remove ${a.label}',
                icon: const PIcon(PIcons.close, size: 18, color: PColors.sub),
                onPressed: () async {
                  await repo.setApp(id, platform: a.platform, value: a.value, label: a.label, on: false);
                  await changed();
                },
              ),
            ),
          ),
        const SizedBox(height: 12),
        SecondaryButton(
          label: 'Add apps',
          onPressed: () async {
            await showPSheet<void>(context, (_) => _AppPicker(listId: id, chosen: apps.map((a) => a.value).toSet()));
            await changed();
          },
        ),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) ...[
          const SizedBox(height: 8),
          PTextButton(
            label: 'Choose a program (.exe)…',
            onPressed: () async {
              final f = await openFile(acceptedTypeGroups: const [
                XTypeGroup(label: 'Programs', extensions: ['exe'])
              ]);
              if (f == null) return;
              final exe = f.name.toLowerCase();
              await repo.setApp(id,
                  platform: 'windows', value: exe, label: f.name.replaceAll(RegExp(r'\.exe$', caseSensitive: false), ''), on: true);
              await changed();
            },
          ),
        ],
      ],
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, String current) async {
    final c = TextEditingController(text: current);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename block list'),
        content: TextField(
            controller: c,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (s) => Navigator.pop(ctx, s)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (v != null && v.trim().isNotEmpty) await ref.read(blockListsRepoProvider).rename(id, v.trim());
  }
}

final _appsProvider = FutureProvider.autoDispose<List<PickableApp>>((ref) async {
  try {
    final apps = await ref.read(appBlockerProvider).listApps();
    return apps..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  } catch (_) {
    return const [];
  }
});

class _AppPicker extends ConsumerStatefulWidget {
  const _AppPicker({required this.listId, required this.chosen});
  final String listId;
  final Set<String> chosen;

  @override
  ConsumerState<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends ConsumerState<_AppPicker> {
  late final Set<String> _chosen = {...widget.chosen};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(_appsProvider);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              decoration: const InputDecoration(
                  hintText: 'Search apps',
                  prefixIcon: Padding(padding: EdgeInsets.all(12), child: PIcon(PIcons.search, size: 18, color: PColors.sub))),
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: apps.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text("Couldn't list apps: $e")),
              data: (all) {
                final list = all.where((a) => _q.isEmpty || a.label.toLowerCase().contains(_q) || a.id.contains(_q)).toList();
                if (list.isEmpty) return Center(child: Text('No apps found.', style: PText.body.copyWith(color: PColors.sub)));
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final a = list[i];
                    final on = _chosen.contains(a.id);
                    return CheckboxListTile(
                      value: on,
                      title: Text(a.label),
                      subtitle: a.category != null ? Text(a.category!) : null,
                      onChanged: (v) async {
                        setState(() => v == true ? _chosen.add(a.id) : _chosen.remove(a.id));
                        await ref
                            .read(blockListsRepoProvider)
                            .setApp(widget.listId, platform: _platformKey, value: a.id, label: a.label, on: v == true);
                      },
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: PrimaryButton(label: 'Done', onPressed: () => Navigator.pop(context)),
          ),
        ],
      ),
    );
  }
}
