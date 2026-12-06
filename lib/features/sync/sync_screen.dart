import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../sync/lan_node.dart';
import '../../sync/sync_controller.dart';
import '../../sync/sync_prefs.dart';

/// Sync over Wi-Fi (roadmap M10): paired devices with Sync now, pairing by code.
class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  @override
  void initState() {
    super.initState();
    // Listening on the Wi-Fi starts here (or at launch once a device is paired).
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(syncProvider.notifier).open());
  }

  @override
  void deactivate() {
    // Leaving the screen closes pairing; after this frame, since providers can't change mid-build.
    final c = ref.read(syncProvider.notifier);
    Future.microtask(c.hideCode);
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    final node = ref.watch(lanNodeProvider);
    final st = ref.watch(syncProvider);
    final c = ref.read(syncProvider.notifier);
    final peers = ref.watch(syncPeersProvider).value ?? const <SyncPeer>[];
    final pairedIds = {for (final p in peers) p.id};
    final nearby = st.nearby.where((n) => !pairedIds.contains(n.id)).toList();
    final msg = st.message ?? '';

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
          const ScreenTitle('Sync'),
        ],
      ),
      children: [
        Text(
          node.supported
              ? 'Keep your phone and laptop in step over your home Wi-Fi. Nothing goes through the internet.'
              : 'Sync works in the Windows and Android apps. A browser can\'t reach your other devices, so it keeps its own data.',
          style: PText.body.copyWith(color: PColors.body),
        ),
        if (node.supported) ...[
          const SizedBox(height: 20),
          if (peers.isNotEmpty) ...[
            const SectionHeader('Your devices'),
            PCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [for (final p in peers) _PeerRow(peer: p, online: st.nearby.any((n) => n.id == p.id))],
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(label: st.busy ? 'Syncing…' : 'Sync now', onPressed: st.busy ? null : () => c.syncAll()),
            _Message(msg),
            const SizedBox(height: 24),
          ],
          const SectionHeader('Add a device'),
          if (st.code != null)
            _CodeCard(code: st.code!, onDone: c.hideCode)
          else ...[
            Text('On one device, show a code. On the other, pick it below and type the code.',
                style: PText.caption.copyWith(color: PColors.sub)),
            const SizedBox(height: 12),
            if (peers.isEmpty)
              PrimaryButton(label: 'Show a code', onPressed: c.showCode)
            else
              SecondaryButton(label: 'Show a code', onPressed: c.showCode),
            if (peers.isEmpty) _Message(msg),
            const SizedBox(height: 16),
            Text('Nearby', style: PText.bodyStrong.copyWith(color: PColors.ink)),
            const SizedBox(height: 6),
            if (nearby.isEmpty)
              Row(
                children: [
                  const PIcon(PIcons.steps, size: 16, color: PColors.sub),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Looking for Prody on this Wi-Fi…', style: PText.caption.copyWith(color: PColors.sub))),
                ],
              )
            else
              PCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  children: [
                    for (final n in nearby)
                      SettingRow(icon: PIcons.user, label: n.name, value: 'Pair', onTap: () => _pairSheet(context, nearby: n)),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: PTextButton(label: 'Type an address instead', onPressed: () => _pairSheet(context)),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            [
              if (st.addresses.isNotEmpty) 'This device: ${st.addresses.join(', ')}${st.port == null ? '' : ' · port ${st.port}'}.',
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) 'If Windows asks, allow Prody on private networks.',
              'Both devices need Prody open.',
            ].join(' '),
            style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub),
          ),
        ],
      ],
    );
  }

  Future<void> _pairSheet(BuildContext context, {NearbyDevice? nearby}) =>
      showPSheet<void>(context, (_) => _PairSheet(nearby: nearby));
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: PMotion.state,
        child: text.isEmpty
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  liveRegion: true,
                  child: Text(text, style: PText.caption.copyWith(color: PColors.body), textAlign: TextAlign.center),
                ),
              ),
      );
}

class _PeerRow extends ConsumerWidget {
  const _PeerRow({required this.peer, required this.online});
  final SyncPeer peer;
  final bool online;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = peer.lastSyncAt;
    final when = last == null ? 'Not synced yet' : 'Synced ${_ago(last)}';
    return SettingRow(
      icon: PIcons.user,
      label: peer.name,
      value: online ? '$when · nearby' : when,
      trailing: IconButton(
        tooltip: 'Forget ${peer.name}',
        icon: const PIcon(PIcons.close, size: 20, color: PColors.sub),
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('Forget ${peer.name}?'),
              content: const Text('Nothing is deleted. The two stop syncing until you pair them again.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Forget')),
              ],
            ),
          );
          if (ok ?? false) await ref.read(syncProvider.notifier).forget(peer.id);
        },
      ),
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }
}

/// The code to type on the other device, shown big for 5 minutes.
class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code, required this.onDone});
  final String code;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => PCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Column(
          children: [
            Text('Type this code on your other device', style: PText.caption.copyWith(color: PColors.sub), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Semantics(
              label: 'Pairing code ${code.split('').join(' ')}',
              excludeSemantics: true,
              child: Text('${code.substring(0, 3)} ${code.substring(3)}',
                  style: PText.display.copyWith(color: PColors.navy, letterSpacing: 4), textAlign: TextAlign.center),
            ),
            Text('Works for 5 minutes, once.', style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub)),
            PTextButton(label: 'Done', onPressed: onDone),
          ],
        ),
      );
}

class _PairSheet extends ConsumerStatefulWidget {
  const _PairSheet({this.nearby});
  final NearbyDevice? nearby;

  @override
  ConsumerState<_PairSheet> createState() => _PairSheetState();
}

class _PairSheetState extends ConsumerState<_PairSheet> {
  final _code = TextEditingController();
  final _host = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _host.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final n = widget.nearby;
    var host = n?.host ?? _host.text.trim();
    var port = n?.port ?? LanNode.httpPort;
    final i = host.lastIndexOf(':');
    if (n == null && i > 0) {
      port = int.tryParse(host.substring(i + 1)) ?? port;
      host = host.substring(0, i);
    }
    final ok = await ref.read(syncProvider.notifier).pair(host, port, _code.text.replaceAll(' ', ''));
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(syncProvider);
    final n = widget.nearby;
    final codeOk = _code.text.replaceAll(' ', '').length == 6;
    final hostOk = n != null || _host.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(n == null ? 'Pair by address' : 'Pair with ${n.name}',
              style: PText.headline.copyWith(color: PColors.ink), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text('On the other device, open Me → Sync and tap "Show a code".',
              style: PText.caption.copyWith(color: PColors.sub), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (n == null) ...[
            TextField(
              controller: _host,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Address', hintText: '192.168.1.20'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9 ]')), LengthLimitingTextInputFormatter(7)],
            style: PText.title2.copyWith(color: PColors.ink, letterSpacing: 4),
            decoration: const InputDecoration(labelText: 'Code'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => codeOk && hostOk && !st.busy ? _go() : null,
          ),
          if ((st.message ?? '').isNotEmpty && !st.busy) ...[
            const SizedBox(height: 10),
            Text(st.message!, style: PText.caption.copyWith(color: PColors.body), textAlign: TextAlign.center),
          ],
          const SizedBox(height: 20),
          PrimaryButton(label: st.busy ? 'Pairing…' : 'Pair', onPressed: codeOk && hostOk && !st.busy ? _go : null),
        ],
      ),
    );
  }
}
