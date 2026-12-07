import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/repos.dart';
import 'package:prody/sync/lan_node.dart';
import 'package:prody/sync/lan_node_io.dart';
import 'package:prody/sync/lan_node_web.dart';
import 'package:prody/sync/sync_prefs.dart';
import 'package:prody/sync/web_bundle.dart';

/// A browser that opened the web app from the laptop: the web node talks to it over real HTTP.
void main() {
  late AppDb laptopDb, browserDb;
  late IoLanNode laptop;
  late WebLanNode browser;

  WebBundle bundle() {
    final a = Archive()
      ..add(ArchiveFile.bytes('index.html', utf8.encode('<html><head><base href="/prody-flutter/"></head></html>')))
      ..add(ArchiveFile.bytes('canvaskit/canvaskit.wasm', [0, 97, 115, 109]))
      ..add(ArchiveFile.bytes('main.dart.js', utf8.encode('main();')));
    return WebBundle.fromZip(Uint8List.fromList(ZipEncoder().encode(a)))!;
  }

  setUp(() async {
    laptopDb = AppDb(NativeDatabase.memory());
    browserDb = AppDb(NativeDatabase.memory());
    laptop = IoLanNode(laptopDb, 'Windows PC', discoveryPort: 47393, preferredPort: 0, webBundle: () async => bundle());
    await laptop.start();
    browser = WebLanNode(browserDb, 'Browser on Windows', origin: Uri.parse('http://127.0.0.1:${laptop.port}/?pair=1#/today'));
  });
  tearDown(() async {
    await laptop.stop();
    await laptopDb.close();
    await browserDb.close();
  });

  Future<HttpClientResponse> get(String path) async {
    final c = HttpClient();
    final r = await (await c.get('127.0.0.1', laptop.port!, path)).close();
    c.close();
    return r;
  }

  test('the laptop serves the web app, rebased to its own root', () async {
    final index = await get('/');
    expect(index.statusCode, 200);
    expect(index.headers.contentType?.mimeType, 'text/html');
    expect(await index.transform(utf8.decoder).join(), contains('<base href="/">'));
    final wasm = await get('/canvaskit/canvaskit.wasm');
    expect(wasm.headers.value('content-type'), 'application/wasm');
    expect((await get('/nope.js')).statusCode, 404);
    expect(await laptop.servesWebApp(), isTrue);
  });

  test('the browser finds the laptop, pairs with its code and syncs both ways', () async {
    expect(browser.supported, isTrue);
    expect(browser.canHost, isFalse);
    await browser.start();
    expect(browser.nearby.single.name, 'Windows PC');

    final code = laptop.openPairing();
    final peer = await browser.pair('ignored', 0, code);
    expect(peer.name, 'Windows PC');
    // The laptop knows the browser can't be called: no port.
    final onLaptop = (await SyncPrefs(laptopDb).peers()).single;
    expect(onLaptop.name, 'Browser on Windows');
    expect(onLaptop.port, isNull);

    await TasksRepo(laptopDb).add(title: 'From the laptop');
    await TasksRepo(browserDb).add(title: 'From the browser');
    final r = await browser.sync(peer, host: 'ignored', port: 0);
    expect(r.received, 1);
    Future<Set<String>> titles(AppDb db) async => {for (final t in await db.select(db.tasks).get()) t.title};
    expect(await titles(browserDb), {'From the laptop', 'From the browser'});
    expect(await titles(laptopDb), {'From the laptop', 'From the browser'});
  });

  test('a page from the internet can\'t sync', () async {
    final pages = WebLanNode(browserDb, 'Browser', origin: Uri.parse('https://spijaae.github.io/prody-flutter/'));
    expect(pages.supported, isFalse);
    await expectLater(pages.pair('x', 0, '123456'), throwsA(isA<SyncException>()));
  });
}
