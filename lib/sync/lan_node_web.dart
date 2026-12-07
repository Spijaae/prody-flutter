import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/db.dart';
import 'lan_node.dart';
import 'sync_client.dart';
import 'sync_prefs.dart';

LanNode createLanNode(AppDb db, String deviceName) => WebLanNode(db, deviceName);

/// The web app syncs only with the Prody device it was opened from (http://<that device>:47322).
/// A browser can't listen or discover, and a page on the internet (GitHub Pages) can't reach
/// home devices at all, so there it keeps its own data.
class WebLanNode extends LanNode {
  WebLanNode(this.db, this.deviceName, {Uri? origin}) : _origin = origin ?? Uri.base;

  final AppDb db;
  @override
  final String deviceName;
  final Uri _origin;
  late final _client = SyncClient(db, _post);

  NearbyDevice? _home;
  final _nearbyCtl = StreamController<List<NearbyDevice>>.broadcast();

  /// The page came from a device on the Wi-Fi (plain http on a local address), not from the internet.
  @override
  bool get supported => _origin.scheme == 'http' && _origin.host.isNotEmpty;
  @override
  bool get canHost => false;
  @override
  Future<bool> servesWebApp() async => false;
  @override
  bool get running => _home != null;
  @override
  int? get port => null;

  String get _host => _origin.host;
  int get _port => _origin.hasPort ? _origin.port : 80;

  /// Asks the device that served this page who it is.
  @override
  Future<void> start() async {
    if (!supported || _home != null) return;
    final (status, body) = await _get('/hello');
    if (status != 200) throw const SyncException('This page wasn\'t opened from a Prody device.');
    final m = jsonDecode(body) as Map<String, Object?>;
    if (m['prody'] != 1) throw const SyncException('This page wasn\'t opened from a Prody device.');
    _home = NearbyDevice(
      id: m['id']! as String,
      name: (m['name'] as String?) ?? 'Prody',
      host: _host,
      port: _port,
      lastSeen: DateTime.now(),
    );
    _nearbyCtl.add(nearby);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<List<String>> addresses() async => const [];

  /// The device this page came from, as the one "nearby" device.
  @override
  List<NearbyDevice> get nearby => [if (_home != null) _home!];
  @override
  Stream<List<NearbyDevice>> get nearbyChanges => _nearbyCtl.stream;

  @override
  String openPairing() => throw const SyncException('A browser can\'t show a code. Type the code from your phone or PC here.');
  @override
  void closePairing() {}
  @override
  Stream<SyncPeer> get pairedHere => const Stream.empty();
  @override
  Stream<void> get syncedHere => const Stream.empty();

  /// Always the device this page came from: its address is this page's address.
  @override
  Future<SyncPeer> pair(String host, int port, String code) async {
    _check();
    return _client.pair(myName: deviceName, host: _host, port: _port, code: code);
  }

  @override
  Future<SyncResult> sync(SyncPeer peer, {required String host, required int port}) async {
    _check();
    return _client.sync(peer, host: _host, port: _port);
  }

  void _check() {
    if (!supported) {
      throw const SyncException('To sync in a browser, open Prody from your phone or PC: Me → Sync → Show QR code.');
    }
  }

  Uri _url(String path) => Uri(scheme: 'http', host: _host, port: _port, path: path);

  Future<(int, String)> _get(String path) async {
    try {
      final r = await http.get(_url(path)).timeout(const Duration(seconds: 6));
      return (r.statusCode, r.body);
    } on TimeoutException {
      throw const SyncException('That device took too long to answer. Try again.');
    } catch (_) {
      throw const SyncException('Couldn\'t reach your device. Check Prody is open on it and this computer is on the same Wi-Fi.');
    }
  }

  Future<(int, String)> _post(String host, int port, String path, String body, {String? id}) async {
    try {
      final r = await http
          .post(_url(path), headers: {'content-type': 'text/plain; charset=utf-8', if (id != null) 'x-prody-id': id}, body: body)
          .timeout(const Duration(seconds: 60));
      return (r.statusCode, r.body);
    } on TimeoutException {
      throw const SyncException('That device took too long to answer. Try again.');
    } catch (_) {
      throw const SyncException('Couldn\'t reach your device. Check Prody is open on it and this computer is on the same Wi-Fi.');
    }
  }
}
