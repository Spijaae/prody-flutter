import '../data/db.dart';
import 'lan_node.dart';
import 'sync_prefs.dart';

/// Browsers can't listen on the network or reach devices on the LAN, so the web app
/// keeps its own data and isn't part of Wi-Fi sync.
LanNode createLanNode(AppDb db, String deviceName) => _WebLanNode(deviceName);

class _WebLanNode extends LanNode {
  _WebLanNode(this.deviceName);
  @override
  final String deviceName;
  @override
  bool get supported => false;
  @override
  bool get running => false;
  @override
  int? get port => null;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<List<String>> addresses() async => const [];
  @override
  List<NearbyDevice> get nearby => const [];
  @override
  Stream<List<NearbyDevice>> get nearbyChanges => const Stream.empty();
  @override
  String openPairing() => throw const SyncException('Sync works in the Windows and Android apps, not in the browser.');
  @override
  void closePairing() {}
  @override
  Stream<SyncPeer> get pairedHere => const Stream.empty();
  @override
  Stream<void> get syncedHere => const Stream.empty();
  @override
  Future<SyncPeer> pair(String host, int port, String code) =>
      throw const SyncException('Sync works in the Windows and Android apps, not in the browser.');
  @override
  Future<SyncResult> sync(SyncPeer peer, {required String host, required int port}) =>
      throw const SyncException('Sync works in the Windows and Android apps, not in the browser.');
}
