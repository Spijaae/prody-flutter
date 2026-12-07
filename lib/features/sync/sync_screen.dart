import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/misc.dart';
import '../../core/widgets/p_icon.dart';
import '../../core/widgets/planning_scaffold.dart';
import '../../sync/lan_node.dart';
import '../../sync/pair_link.dart';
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
    final home = node.canHost ? null : st.nearby.firstOrNull;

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
          switch ((node.supported, node.canHost)) {
            (_, true) => 'Keep your phone, laptop and browsers in step over your home Wi-Fi. Nothing goes through the internet.',
            (true, false) => 'This page comes from ${home?.name ?? 'your Prody device'} on your Wi-Fi. '
                'Pair once, and it syncs whenever this page is open.',
            _ => "This page is on the internet, so it can't reach your devices and keeps its own data. "
                'To sync in a browser, open Prody from your phone or PC instead: on it, go to Me → Sync → Show QR code, '
                "then scan the code with your phone's camera, or type the address under it into this browser.",
          },
          style: PText.body.copyWith(color: PColors.body),
        ),
        if (node.supported) ...[
          const SizedBox(height: 20),
          if (peers.isNotEmpty) ...[
            const SectionHeader('Your devices'),
            PCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  for (final p in peers)
                    _PeerRow(peer: p, online: st.nearby.any((n) => n.id == p.id), callsIn: node.canHost && p.port == null),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(label: st.busy ? 'Syncing…' : 'Sync now', onPressed: st.busy ? null : () => c.syncAll()),
            _Message(msg),
            const SizedBox(height: 24),
          ],
          if (node.canHost)
            ..._addDevice(context, st, c, peers: peers, nearby: nearby, msg: msg)
          else if (home != null && !pairedIds.contains(home.id)) ...[
            const SectionHeader('Pair this browser'),
            Text('On ${home.name}, open Me → Sync → Show QR code, then type its code here.',
                style: PText.caption.copyWith(color: PColors.sub)),
            const SizedBox(height: 12),
            PrimaryButton(label: st.busy ? 'Pairing…' : 'Type the code', onPressed: st.busy ? null : () => _pairSheet(context, nearby: home)),
            _Message(msg),
          ] else if (home == null)
            _Message(msg),
          if (node.canHost) ...[
            const SizedBox(height: 20),
            Text(
              [
                if (st.addresses.isNotEmpty) 'This device: ${PairLink.rank(st.addresses).join(', ')}${st.port == null ? '' : ' · port ${st.port}'}.',
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) 'If Windows asks, allow Prody on private networks.',
                'Both devices need Prody open.',
              ].join(' '),
              style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub),
            ),
          ],
        ],
      ],
    );
  }

  /// Phones and tablets scan; computers show the code (a laptop camera is awkward for this).
  static bool get _canScan => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  List<Widget> _addDevice(BuildContext context, SyncState st, SyncController c,
      {required List<SyncPeer> peers, required List<NearbyDevice> nearby, required String msg}) {
    if (st.code != null) {
      return [
        const SectionHeader('Add a device'),
        _QrCard(code: st.code!, link: st.link, webAddress: st.servesWeb ? st.webAddress : null, onDone: c.hideCode),
      ];
    }
    final first = peers.isEmpty;
    return [
      const SectionHeader('Add a device'),
      Text(
        _canScan
            ? 'Scan the QR code your other device shows, or show one here.'
            : 'Show a QR code here and scan it with Prody on your phone. Any phone camera opens Prody in the browser, ready to pair.',
        style: PText.caption.copyWith(color: PColors.sub),
      ),
      const SizedBox(height: 12),
      if (_canScan) ...[
        if (first)
          PrimaryButton(label: 'Scan QR code', onPressed: st.busy ? null : () => _scan(context, c))
        else
          SecondaryButton(label: 'Scan QR code', onPressed: st.busy ? null : () => _scan(context, c)),
        const SizedBox(height: 10),
        SecondaryButton(label: 'Show QR code', onPressed: c.showCode),
      ] else if (first)
        PrimaryButton(label: 'Show QR code', onPressed: c.showCode)
      else
        SecondaryButton(label: 'Show QR code', onPressed: c.showCode),
      if (first) _Message(msg),
      if (nearby.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('Nearby', style: PText.bodyStrong.copyWith(color: PColors.ink)),
        const SizedBox(height: 6),
        PCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final n in nearby) SettingRow(icon: PIcons.user, label: n.name, value: 'Pair', onTap: () => _pairSheet(context, nearby: n)),
            ],
          ),
        ),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: PTextButton(label: 'Type a code or link instead', onPressed: () => _pairSheet(context)),
      ),
    ];
  }

  Future<void> _scan(BuildContext context, SyncController c) async {
    final link = await context.push<PairLink>('/sync/scan');
    if (link != null) await c.pairLink(link);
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
  const _PeerRow({required this.peer, required this.online, this.callsIn = false});
  final SyncPeer peer;
  final bool online;

  /// A browser: it syncs when its page is open, this device never calls it.
  final bool callsIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = peer.lastSyncAt;
    final when = last == null ? 'Not synced yet' : 'Synced ${_ago(last)}';
    return SettingRow(
      icon: PIcons.user,
      label: peer.name,
      value: online && !callsIn ? '$when · nearby' : when,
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
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }
}

/// The pairing QR, with the code under it for typing, shown for 5 minutes.
class _QrCard extends StatelessWidget {
  const _QrCard({required this.code, required this.link, required this.webAddress, required this.onDone});
  final String code;
  final String? link;
  final String? webAddress;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final caption = PText.caption.copyWith(color: PColors.sub);
    return PCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        children: [
          if (link != null) ...[
            Semantics(
              label: 'Pairing QR code',
              image: true,
              child: QrImageView(
                data: link!,
                size: 208,
                padding: const EdgeInsets.all(8),
                backgroundColor: PColors.card,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: PColors.ink),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: PColors.ink),
              ),
            ),
            const SizedBox(height: 8),
            Text('Scan with Prody on your other device, or type this code there:', style: caption, textAlign: TextAlign.center),
          ] else
            Text("This device isn't on a Wi-Fi network. Type this code on your other device:", style: caption, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Semantics(
            label: 'Pairing code ${code.split('').join(' ')}',
            excludeSemantics: true,
            child: Text('${code.substring(0, 3)} ${code.substring(3)}',
                style: PText.title2.copyWith(color: PColors.navy, letterSpacing: 4), textAlign: TextAlign.center),
          ),
          Text('Works for 5 minutes, once.', style: PText.micro.copyWith(fontWeight: FontWeight.w400, color: PColors.sub)),
          if (webAddress != null) ...[
            const SizedBox(height: 12),
            Text('In a browser on this Wi-Fi, open', style: caption, textAlign: TextAlign.center),
            SelectableText(webAddress!, style: PText.bodyStrong.copyWith(color: PColors.ink), textAlign: TextAlign.center),
          ],
          PTextButton(label: 'Done', onPressed: onDone),
        ],
      ),
    );
  }
}

class _PairSheet extends ConsumerStatefulWidget {
  const _PairSheet({this.nearby});
  final NearbyDevice? nearby;

  @override
  ConsumerState<_PairSheet> createState() => _PairSheetState();
}

class _PairSheetState extends ConsumerState<_PairSheet> {
  final _code = TextEditingController();
  final _link = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _link.dispose();
    super.dispose();
  }

  String get _digits => _code.text.replaceAll(' ', '');
  PairLink? get _parsed => PairLink.parse(_link.text);

  Future<void> _go() async {
    final c = ref.read(syncProvider.notifier);
    final n = widget.nearby;
    final ok = n != null ? await c.pair(n.host, n.port, _digits) : await c.pairLink(_parsed!);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(syncProvider);
    final n = widget.nearby;
    final ready = (n != null ? _digits.length == 6 : _parsed != null) && !st.busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(n == null ? 'Pair by code' : 'Pair with ${n.name}', style: PText.headline.copyWith(color: PColors.ink), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
            n == null
                ? 'On the other device, open Me → Sync → Show QR code. Type the address and code under it, or paste its link.'
                : 'On ${n.name}, open Me → Sync → Show QR code and type the code under it.',
            style: PText.caption.copyWith(color: PColors.sub),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (n == null)
            TextField(
              controller: _link,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Address and code, or link', hintText: '192.168.1.20 123 456'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => ready ? _go() : null,
            )
          else
            TextField(
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9 ]')), LengthLimitingTextInputFormatter(7)],
              style: PText.title2.copyWith(color: PColors.ink, letterSpacing: 4),
              decoration: const InputDecoration(labelText: 'Code'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => ready ? _go() : null,
            ),
          if ((st.message ?? '').isNotEmpty && !st.busy) ...[
            const SizedBox(height: 10),
            Text(st.message!, style: PText.caption.copyWith(color: PColors.body), textAlign: TextAlign.center),
          ],
          const SizedBox(height: 20),
          PrimaryButton(label: st.busy ? 'Pairing…' : 'Pair', onPressed: ready ? _go : null),
        ],
      ),
    );
  }
}
