import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../data/db.dart';
import 'lan_node.dart';
import 'sync_client.dart';
import 'sync_crypto.dart';
import 'sync_prefs.dart';
import 'sync_store.dart';
import 'web_bundle.dart';

LanNode createLanNode(AppDb db, String deviceName) => IoLanNode(db, deviceName);

class IoLanNode extends LanNode {
  IoLanNode(
    this.db,
    this.deviceName, {
    this.discoveryPort = LanNode.discoveryPort,
    this.preferredPort = LanNode.httpPort,
    Future<WebBundle?> Function()? webBundle,
  })  : prefs = SyncPrefs(db),
        _loadBundle = webBundle ?? WebBundle.load;

  final AppDb db;
  final SyncPrefs prefs;
  final Future<WebBundle?> Function() _loadBundle;
  Future<WebBundle?>? _bundle;
  late final _client = SyncClient(db, _post);
  @override
  final String deviceName;
  final int discoveryPort;
  final int preferredPort;

  static const _codeLife = Duration(minutes: 5);
  static const _maxBody = 32 * 1024 * 1024;

  HttpServer? _server;
  RawDatagramSocket? _udp;
  Timer? _announce;
  String? _id;

  final _nearby = <String, NearbyDevice>{};
  final _nearbyCtl = StreamController<List<NearbyDevice>>.broadcast();
  final _pairedCtl = StreamController<SyncPeer>.broadcast();
  final _syncedCtl = StreamController<void>.broadcast();

  String? _code;
  DateTime? _codeUntil;
  int _attempts = 0;

  @override
  bool get supported => true;
  @override
  bool get canHost => true;
  @override
  Future<bool> servesWebApp() async => (await (_bundle ??= _loadBundle())) != null;
  @override
  bool get running => _server != null;
  @override
  int? get port => _server?.port;
  @override
  List<NearbyDevice> get nearby => _nearby.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  @override
  Stream<List<NearbyDevice>> get nearbyChanges => _nearbyCtl.stream;
  @override
  Stream<SyncPeer> get pairedHere => _pairedCtl.stream;
  @override
  Stream<void> get syncedHere => _syncedCtl.stream;

  @override
  Future<void> start() async {
    if (_server != null) return;
    _id = await prefs.deviceId();
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort);
    } on SocketException {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0); // port taken: any free one
    }
    _server!.listen((r) => unawaited(_handle(r)));
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryPort, reuseAddress: true)
        ..broadcastEnabled = true
        ..listen(_onDatagram);
      _announce = Timer.periodic(const Duration(seconds: 3), (_) => _sayHello());
      _sayHello();
    } on SocketException {
      // Discovery off (port in use or blocked); typing the address by hand still works.
    }
  }

  @override
  Future<void> stop() async {
    _announce?.cancel();
    _announce = null;
    _udp?.close();
    _udp = null;
    await _server?.close(force: true);
    _server = null;
    _nearby.clear();
    _nearbyCtl.add(const []);
  }

  @override
  Future<List<String>> addresses() async {
    final out = <String>[];
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        if (!a.isLoopback && !a.isLinkLocal) out.add(a.address);
      }
    }
    return out;
  }

  // ── Discovery ────────────────────────────────────────────────────────────

  void _sayHello() {
    final udp = _udp;
    if (udp == null || _server == null) return;
    final msg = utf8.encode(jsonEncode({'prody': 1, 'id': _id, 'name': deviceName, 'port': _server!.port}));
    try {
      udp.send(msg, InternetAddress('255.255.255.255'), discoveryPort);
    } on SocketException {
      // No network right now.
    }
    final cutoff = DateTime.now().subtract(const Duration(seconds: 12));
    final before = _nearby.length;
    _nearby.removeWhere((_, d) => d.lastSeen.isBefore(cutoff));
    if (_nearby.length != before) _nearbyCtl.add(nearby);
  }

  void _onDatagram(RawSocketEvent e) {
    if (e != RawSocketEvent.read) return;
    final d = _udp?.receive();
    if (d == null) return;
    try {
      final m = jsonDecode(utf8.decode(d.data)) as Map<String, Object?>;
      if (m['prody'] != 1 || m['id'] == _id) return;
      final id = m['id']! as String;
      final isNew = !_nearby.containsKey(id);
      _nearby[id] = NearbyDevice(
        id: id,
        name: (m['name'] as String?) ?? 'Prody',
        host: d.address.address,
        port: m['port']! as int,
        lastSeen: DateTime.now(),
      );
      if (isNew) _nearbyCtl.add(nearby);
    } catch (_) {
      // Not ours.
    }
  }

  // ── Server ───────────────────────────────────────────────────────────────

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final path = req.uri.path;
      if (req.method == 'GET' && path == '/hello') {
        return _json(res, 200, {'prody': 1, 'id': _id, 'name': deviceName});
      }
      if (req.method == 'GET' || req.method == 'HEAD') return await _serveWebApp(req, res);
      if (req.method != 'POST') return _json(res, 404, {'error': 'not found'});
      final body = await _readBody(req);
      if (path == '/pair') return await _servePair(req, res, body);
      if (path == '/sync') return await _serveSync(req, res, body);
      return _json(res, 404, {'error': 'not found'});
    } catch (e) {
      try {
        _json(res, 400, {'error': 'bad request'});
      } catch (_) {}
    }
  }

  /// The web app, for browsers on the same Wi-Fi.
  Future<void> _serveWebApp(HttpRequest req, HttpResponse res) async {
    final bundle = await (_bundle ??= _loadBundle());
    if (bundle == null) {
      res.statusCode = 404;
      res.headers.contentType = ContentType.html;
      res.write('<!doctype html><meta charset="utf-8"><title>Prody</title>'
          '<p style="font-family:sans-serif">This Prody build doesn\'t include the web app.</p>');
      return res.close();
    }
    final path = '/${req.uri.pathSegments.join('/')}';
    final f = bundle.file(path);
    if (f == null) return _json(res, 404, {'error': 'not found'});
    res.headers
      ..set(HttpHeaders.contentTypeHeader, f.type)
      ..set(HttpHeaders.cacheControlHeader, f.fresh ? 'no-cache' : 'max-age=3600')
      ..set('x-content-type-options', 'nosniff');
    res.contentLength = f.bytes.length;
    if (req.method == 'GET') res.add(f.bytes);
    await res.close();
  }

  Future<void> _servePair(HttpRequest req, HttpResponse res, String body) async {
    final m = jsonDecode(body) as Map<String, Object?>;
    final code = _code;
    if (code == null || _codeUntil == null || DateTime.now().isAfter(_codeUntil!)) {
      return _json(res, 403, {'error': 'no-code'});
    }
    final id = m['id']! as String;
    final nonce = m['nonce']! as String;
    final key = SyncCrypto.pairingKey(code, nonce);
    if (!SyncCrypto.same(SyncCrypto.proof(key, id), m['proof']! as String)) {
      if (++_attempts >= 5) closePairing(); // guessing: stop accepting this code
      return _json(res, 403, {'error': 'wrong-code'});
    }
    final secret = base64.encode(SyncCrypto.randomBytes(32));
    final peer = SyncPeer(
      id: id,
      name: (m['name'] as String?) ?? 'Prody',
      secret: secret,
      host: req.connectionInfo?.remoteAddress.address,
      port: m['port'] as int?,
    );
    await prefs.savePeer(peer);
    closePairing();
    _pairedCtl.add(peer);
    return _json(res, 200, {'id': _id, 'name': deviceName, 'box': await SyncCrypto.seal(key, secret)});
  }

  Future<void> _serveSync(HttpRequest req, HttpResponse res, String body) async {
    final from = req.headers.value('x-prody-id');
    final peer = (await prefs.peers()).where((p) => p.id == from).firstOrNull;
    if (peer == null) return _json(res, 401, {'error': 'not-paired'});
    final String plain;
    try {
      plain = await SyncCrypto.open(peer.key, body);
    } catch (_) {
      return _json(res, 401, {'error': 'not-paired'});
    }
    final m = jsonDecode(plain) as Map<String, Object?>;
    final incoming = [for (final c in m['changes']! as List) RowChange.fromJson((c as Map).cast<String, Object?>())];
    await SyncStore.apply(db, incoming);
    final out = await SyncStore.changesSince(db, m['since']! as int);
    await prefs.savePeer(peer.copyWith(
      host: req.connectionInfo?.remoteAddress.address,
      port: m['port'] as int?,
      lastSyncAt: DateTime.now(),
    ));
    if (incoming.isNotEmpty || out.isNotEmpty) _syncedCtl.add(null);
    res.headers.contentType = ContentType.text;
    res.write(await SyncCrypto.seal(peer.key, jsonEncode({'changes': [for (final c in out) c.toJson()]})));
    await res.close();
  }

  // ── Pairing ──────────────────────────────────────────────────────────────

  @override
  String openPairing() {
    _code = SyncCrypto.pairingCode();
    _codeUntil = DateTime.now().add(_codeLife);
    _attempts = 0;
    return _code!;
  }

  @override
  void closePairing() {
    _code = null;
    _codeUntil = null;
  }

  // ── Client ───────────────────────────────────────────────────────────────

  @override
  Future<SyncPeer> pair(String host, int port, String code) async {
    await start();
    return _client.pair(myName: deviceName, myPort: _server?.port, host: host, port: port, code: code);
  }

  @override
  Future<SyncResult> sync(SyncPeer peer, {required String host, required int port}) async {
    await start();
    return _client.sync(peer, myPort: _server?.port, host: host, port: port);
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Future<(int, String)> _post(String host, int port, String path, String body, {String? id}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.post(host, port, path);
      req.headers.contentType = ContentType.text;
      if (id != null) req.headers.set('x-prody-id', id);
      req.write(body);
      final res = await req.close().timeout(const Duration(seconds: 60));
      final text = await res.transform(utf8.decoder).join();
      return (res.statusCode, text);
    } on SocketException {
      throw const SyncException('Couldn\'t reach that device. Check both are on the same Wi-Fi with Prody open.');
    } on TimeoutException {
      throw const SyncException('That device took too long to answer. Try again.');
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _readBody(HttpRequest req) async {
    final b = BytesBuilder(copy: false);
    await for (final chunk in req) {
      b.add(chunk);
      if (b.length > _maxBody) throw const FormatException('too big');
    }
    return utf8.decode(b.takeBytes());
  }

  void _json(HttpResponse res, int status, Map<String, Object?> body) {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    unawaited(res.close());
  }
}
