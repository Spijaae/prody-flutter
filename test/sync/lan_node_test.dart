import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/repos.dart';
import 'package:prody/sync/lan_node.dart';
import 'package:prody/sync/lan_node_io.dart';
import 'package:prody/sync/sync_prefs.dart';

void main() {
  late AppDb phoneDb, laptopDb;
  late IoLanNode phone, laptop;

  setUp(() async {
    phoneDb = AppDb(NativeDatabase.memory());
    laptopDb = AppDb(NativeDatabase.memory());
    phone = IoLanNode(phoneDb, 'Phone', discoveryPort: 47391, preferredPort: 0);
    laptop = IoLanNode(laptopDb, 'Laptop', discoveryPort: 47392, preferredPort: 0);
    await phone.start();
    await laptop.start();
  });
  tearDown(() async {
    await phone.stop();
    await laptop.stop();
    await phoneDb.close();
    await laptopDb.close();
  });

  test('pair with the code, then sync both ways', () async {
    // Wrong code first: refused, and nothing is saved.
    final code = laptop.openPairing();
    final wrong = code == '123456' ? '654321' : '123456';
    await expectLater(phone.pair('127.0.0.1', laptop.port!, wrong), throwsA(isA<SyncException>()));
    expect(await SyncPrefs(phoneDb).peers(), isEmpty);

    final pairedOnLaptop = laptop.pairedHere.first;
    final peer = await phone.pair('127.0.0.1', laptop.port!, code);
    expect(peer.name, 'Laptop');
    expect((await pairedOnLaptop).name, 'Phone');
    // The code is used up.
    await expectLater(phone.pair('127.0.0.1', laptop.port!, code), throwsA(isA<SyncException>()));

    await TasksRepo(phoneDb).add(title: 'From the phone', priority: 1);
    final laptopTask = await TasksRepo(laptopDb).add(title: 'From the laptop');
    final r = await phone.sync(peer, host: '127.0.0.1', port: laptop.port!);
    expect(r.received, 1);
    Future<Set<String>> titles(AppDb db) async => {for (final t in await db.select(db.tasks).get()) t.title};
    expect(await titles(phoneDb), {'From the phone', 'From the laptop'});
    expect(await titles(laptopDb), {'From the phone', 'From the laptop'});

    // An edit on the laptop arrives on the next sync; nothing is resent needlessly.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await TasksRepo(laptopDb).updateTask(laptopTask, const TasksCompanion(title: Value('Edited on laptop')));
    final again = (await SyncPrefs(phoneDb).peers()).single;
    final r2 = await phone.sync(again, host: '127.0.0.1', port: laptop.port!);
    expect(r2.received, 1);
    expect(await titles(phoneDb), {'From the phone', 'Edited on laptop'});
  });

  test('an unpaired or forgotten device is refused', () async {
    final code = laptop.openPairing();
    final peer = await phone.pair('127.0.0.1', laptop.port!, code);
    await SyncPrefs(laptopDb).forget((await SyncPrefs(phoneDb).deviceId()));
    await expectLater(
      phone.sync(peer, host: '127.0.0.1', port: laptop.port!),
      throwsA(isA<SyncException>().having((e) => e.message, 'message', contains('Pair again'))),
    );
  });

  test('a device that is not there gives a clear message', () async {
    final code = laptop.openPairing();
    final peer = await phone.pair('127.0.0.1', laptop.port!, code);
    final port = laptop.port!;
    await laptop.stop();
    await expectLater(
      phone.sync(peer, host: '127.0.0.1', port: port),
      throwsA(isA<SyncException>().having((e) => e.message, 'message', contains('same Wi-Fi'))),
    );
  });
}
