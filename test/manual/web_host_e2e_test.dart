// Manual end-to-end check (skipped unless PRODY_E2E is set): serves the real web bundle
// from an app node, writes the pairing link to $PRODY_E2E, and waits for a browser to pair and sync.
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/repos.dart';
import 'package:prody/sync/lan_node_io.dart';
import 'package:prody/sync/pair_link.dart';
import 'package:prody/sync/sync_prefs.dart';
import 'package:prody/sync/web_bundle.dart';

void main() {
  final out = Platform.environment['PRODY_E2E'];
  test('a browser pairs from the QR link and syncs', () async {
    final db = AppDb(NativeDatabase.memory());
    await TasksRepo(db).add(title: 'Made on the laptop', date: DateTime.now());
    final zip = File('assets/web_bundle/prody_web.zip').readAsBytesSync();
    final node = IoLanNode(db, 'Windows PC', discoveryPort: 47394, webBundle: () async => WebBundle.fromZip(Uint8List.fromList(zip)));
    await node.start();
    final code = node.openPairing();
    final link = PairLink.build(await node.addresses(), node.port!, code)!;
    final paired = node.pairedHere.first;
    final synced = node.syncedHere.first;
    File(out!).writeAsStringSync(link);
    final peer = await paired.timeout(const Duration(minutes: 3));
    await synced.timeout(const Duration(minutes: 1));
    stdout.writeln('PAIRED ${peer.name} port=${peer.port} peers=${(await SyncPrefs(db).peers()).length}');
    stdout.writeln('TASKS ${(await db.select(db.tasks).get()).map((t) => t.title).toList()}');
    await Future<void>.delayed(const Duration(seconds: 20)); // let the browser finish rendering
    await node.stop();
  }, timeout: const Timeout(Duration(minutes: 5)), skip: out == null ? 'manual' : false);
}
