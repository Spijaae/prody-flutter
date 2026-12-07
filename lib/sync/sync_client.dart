import 'dart:convert';

import '../data/db.dart';
import 'lan_node.dart';
import 'sync_crypto.dart';
import 'sync_prefs.dart';
import 'sync_store.dart';

/// Sends one request to a device on the Wi-Fi: (status, body). Throws [SyncException] when unreachable.
typedef SyncPost = Future<(int, String)> Function(String host, int port, String path, String body, {String? id});

/// The asking side of pairing and sync, shared by the apps (dart:io) and the browser.
class SyncClient {
  SyncClient(this.db, this.post) : prefs = SyncPrefs(db);

  final AppDb db;
  final SyncPrefs prefs;
  final SyncPost post;

  /// Pairs with the device at [host] that is showing [code].
  /// [myPort] is where this device listens; null for a browser, which can't (the other side then
  /// waits for it to call instead of calling it).
  Future<SyncPeer> pair({required String myName, int? myPort, required String host, required int port, required String code}) async {
    final myId = await prefs.deviceId();
    final nonce = base64.encode(SyncCrypto.randomBytes(16));
    final key = SyncCrypto.pairingKey(code.replaceAll(' ', '').trim(), nonce);
    final (status, body) = await post(host, port, '/pair', jsonEncode({
      'id': myId,
      'name': myName,
      'nonce': nonce,
      'port': myPort,
      'proof': SyncCrypto.proof(key, myId),
    }));
    if (status == 403) {
      final err = (jsonDecode(body) as Map)['error'];
      throw SyncException(err == 'no-code'
          ? 'That code has expired. Show a new one on the other device.'
          : 'That code doesn\'t match. Check the code on the other device.');
    }
    if (status != 200) throw const SyncException('Pairing failed. Try again.');
    final m = jsonDecode(body) as Map<String, Object?>;
    final secret = await SyncCrypto.open(key, m['box']! as String);
    final peer = SyncPeer(id: m['id']! as String, name: m['name']! as String, secret: secret, host: host, port: port);
    await prefs.savePeer(peer);
    return peer;
  }

  /// Sends our changes and receives theirs until both are up to date.
  Future<SyncResult> sync(SyncPeer peer, {int? myPort, required String host, required int port}) async {
    final myId = await prefs.deviceId();
    var p = peer;
    var sent = 0, received = 0;
    for (var round = 0; round < 10; round++) {
      final local = await SyncStore.changesSince(db, p.sentUpTo, limit: 100000);
      final payload = await SyncCrypto.seal(
          p.key, jsonEncode({'since': p.gotUpTo, 'port': myPort, 'changes': [for (final c in local) c.toJson()]}));
      final (status, body) = await post(host, port, '/sync', payload, id: myId);
      if (status == 401) throw SyncException('${p.name} doesn\'t know this device any more. Pair again.');
      if (status != 200) throw SyncException('Couldn\'t sync with ${p.name}. Try again.');
      final String plain;
      try {
        plain = await SyncCrypto.open(p.key, body);
      } catch (_) {
        throw SyncException('${p.name} answered with the wrong key. Pair again.');
      }
      final theirs = [for (final c in (jsonDecode(plain) as Map)['changes'] as List) RowChange.fromJson((c as Map).cast<String, Object?>())];
      received += await SyncStore.apply(db, theirs);
      sent += local.length;
      p = p.copyWith(
        sentUpTo: local.isEmpty ? p.sentUpTo : local.map((c) => c.seq).reduce((a, b) => a > b ? a : b),
        gotUpTo: theirs.isEmpty ? p.gotUpTo : theirs.map((c) => c.seq).reduce((a, b) => a > b ? a : b),
        host: host,
        port: port,
        lastSyncAt: DateTime.now(),
      );
      await prefs.savePeer(p);
      // Done when nothing new is left on our side (theirs came complete in one answer).
      if ((await SyncStore.changesSince(db, p.sentUpTo, limit: 1)).isEmpty) break;
    }
    return SyncResult(sent: sent, received: received);
  }
}
