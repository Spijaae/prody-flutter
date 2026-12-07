import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import 'lan_node.dart';
import 'pair_link.dart';
import 'sync_prefs.dart';

String _deviceName() {
  final os = switch (defaultTargetPlatform) {
    TargetPlatform.android => 'Android phone',
    TargetPlatform.windows => 'Windows PC',
    TargetPlatform.iOS => 'iPhone',
    TargetPlatform.macOS => 'Mac',
    TargetPlatform.linux => 'Linux PC',
    _ => 'This device',
  };
  // In a browser, defaultTargetPlatform is the computer's OS.
  return kIsWeb ? 'Browser on $os' : os;
}

final lanNodeProvider = Provider<LanNode>((ref) {
  final node = LanNode.create(ref.watch(dbProvider), deviceName: _deviceName());
  ref.onDispose(() => unawaited(node.stop()));
  return node;
});

final syncPeersProvider = StreamProvider<List<SyncPeer>>((ref) => SyncPrefs(ref.watch(dbProvider)).watchPeers());

class SyncState {
  const SyncState({
    this.nearby = const [],
    this.code,
    this.link,
    this.busy = false,
    this.message,
    this.addresses = const [],
    this.port,
    this.servesWeb = false,
  });
  final List<NearbyDevice> nearby;

  /// Code shown on this device while pairing is open, and the link its QR holds.
  final String? code;
  final String? link;

  /// Browsers on the Wi-Fi can open Prody from this device.
  final bool servesWeb;
  final bool busy;

  /// Last outcome, in words ("Synced with Windows PC").
  final String? message;
  final List<String> addresses;
  final int? port;

  SyncState copyWith({
    List<NearbyDevice>? nearby,
    String? code,
    String? link,
    bool clearCode = false,
    bool? busy,
    String? message,
    List<String>? addresses,
    int? port,
    bool? servesWeb,
  }) =>
      SyncState(
        nearby: nearby ?? this.nearby,
        code: clearCode ? null : (code ?? this.code),
        link: clearCode ? null : (link ?? this.link),
        busy: busy ?? this.busy,
        message: message ?? this.message,
        addresses: addresses ?? this.addresses,
        port: port ?? this.port,
        servesWeb: servesWeb ?? this.servesWeb,
      );

  /// What to type in a browser on the same Wi-Fi to open Prody from this device.
  String? get webAddress {
    final a = PairLink.rank(addresses);
    return a.isEmpty || port == null ? null : 'http://${a.first}:$port';
  }
}

/// Runs Wi-Fi sync (roadmap M10). The node only listens on the network once a device is
/// paired or the Sync screen is open, then syncs on open, on resume and every 10 minutes.
class SyncController extends Notifier<SyncState> {
  static const every = Duration(minutes: 10);

  LanNode get _node => ref.read(lanNodeProvider);
  SyncPrefs get _prefs => SyncPrefs(ref.read(dbProvider));
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _timer;

  @override
  SyncState build() {
    final node = ref.watch(lanNodeProvider);
    _subs.addAll([
      node.nearbyChanges.listen((n) => state = state.copyWith(nearby: n)),
      node.pairedHere.listen((p) => state = state.copyWith(clearCode: true, message: 'Paired with ${p.name}.')),
    ]);
    ref.onDispose(() {
      for (final s in _subs) {
        unawaited(s.cancel());
      }
      _timer?.cancel();
    });
    if (node.supported) Future.microtask(_autoStart);
    return const SyncState();
  }

  Future<void> _autoStart() async {
    final peers = await _prefs.peers();
    // A browser opened from a QR ("...?pair=123456") pairs on its own.
    final code = kIsWeb ? Uri.base.queryParameters['pair'] : null;
    if (code != null) {
      await open();
      final home = _node.nearby.firstOrNull;
      if (home != null && !peers.any((p) => p.id == home.id)) {
        await pair(home.host, home.port, code);
        return;
      }
    }
    if (peers.isEmpty) return;
    await open();
    await syncAll(quiet: true);
  }

  /// Starts listening and discovery (Sync screen opened, or a device is paired).
  Future<void> open() async {
    if (!_node.supported) return;
    try {
      await _node.start();
    } on SyncException catch (e) {
      state = state.copyWith(message: e.message);
      return;
    } catch (_) {
      state = state.copyWith(message: "Couldn't start sync on this network.");
      return;
    }
    _timer ??= Timer.periodic(every, (_) => unawaited(syncAll(quiet: true)));
    state = state.copyWith(
      addresses: await _node.addresses(),
      port: _node.port,
      nearby: _node.nearby,
      servesWeb: await _node.servesWebApp(),
    );
  }

  /// Opens pairing for 5 minutes and shows its QR.
  Future<void> showCode() async {
    await open();
    final code = _node.openPairing();
    state = state.copyWith(code: code, link: PairLink.build(state.addresses, state.port ?? LanNode.httpPort, code), message: '');
  }

  /// Pairs from a scanned or pasted link, trying each address the other device listed.
  Future<bool> pairLink(PairLink link) async {
    for (final h in link.hosts) {
      if (await pair(h, link.port, link.code)) return true;
      // Only an unreachable address is worth retrying on the next one.
      if (!(state.message ?? '').contains('reach')) return false;
    }
    return false;
  }

  void hideCode() {
    _node.closePairing();
    state = state.copyWith(clearCode: true);
  }

  /// Pairs with a device showing [code], then syncs with it straight away.
  Future<bool> pair(String host, int port, String code) async {
    state = state.copyWith(busy: true, message: '');
    try {
      final peer = await _node.pair(host, port, code);
      await _syncOne(peer, host, port);
      state = state.copyWith(busy: false, message: 'Paired and synced with ${peer.name}.');
      return true;
    } on SyncException catch (e) {
      state = state.copyWith(busy: false, message: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(busy: false, message: 'Pairing failed. Try again.');
      return false;
    }
  }

  /// Syncs with every paired device that can be reached. [quiet] keeps errors off screen.
  Future<void> syncAll({bool quiet = false}) async {
    if (!_node.supported || state.busy) return;
    final peers = await _prefs.peers();
    if (peers.isEmpty) return;
    await open();
    if (!quiet) state = state.copyWith(busy: true, message: '');
    final done = <String>[], failed = <String>[];
    String? reason;
    for (final p in peers) {
      // A browser can't be called; it syncs whenever its page is open.
      if (_node.canHost && p.port == null) continue;
      final seen = state.nearby.where((n) => n.id == p.id).firstOrNull;
      final host = seen?.host ?? p.host;
      final port = seen?.port ?? p.port ?? LanNode.httpPort;
      if (host == null) {
        failed.add(p.name);
        continue;
      }
      try {
        await _syncOne(p, host, port);
        done.add(p.name);
      } on SyncException catch (e) {
        failed.add(p.name);
        reason = e.message;
      } catch (_) {
        failed.add(p.name);
      }
    }
    if (quiet || (done.isEmpty && failed.isEmpty)) {
      if (!quiet) state = state.copyWith(busy: false);
      return;
    }
    state = state.copyWith(
      busy: false,
      message: failed.isEmpty
          ? 'Synced with ${done.join(' and ')}.'
          : (reason ?? "Couldn't reach ${failed.join(' and ')}. Open Prody there, on the same Wi-Fi."),
    );
  }

  Future<void> _syncOne(SyncPeer p, String host, int port) => _node.sync(p, host: host, port: port);

  Future<void> forget(String id) async {
    await _prefs.forget(id);
    state = state.copyWith(message: '');
  }
}

final syncProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);
