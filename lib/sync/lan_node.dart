import '../data/db.dart';
import 'lan_node_web.dart' if (dart.library.io) 'lan_node_io.dart' as impl;
import 'sync_prefs.dart';

/// Another Prody seen on this Wi-Fi.
class NearbyDevice {
  const NearbyDevice({required this.id, required this.name, required this.host, required this.port, required this.lastSeen});
  final String id;
  final String name;
  final String host;
  final int port;
  final DateTime lastSeen;
}

/// Result of one sync with a peer.
class SyncResult {
  const SyncResult({required this.sent, required this.received});
  final int sent;
  final int received;
}

/// Thrown with a sentence the user can act on.
class SyncException implements Exception {
  const SyncException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sync over the local Wi-Fi (roadmap M10). Devices announce themselves by UDP broadcast,
/// pair once with a 6-digit code (shown as a QR, see pair_link.dart), then exchange changes
/// over HTTP on the LAN, sealed with the key from pairing. The apps also serve the web app,
/// so a browser on the same Wi-Fi can pair and sync with the device it was opened from.
/// No server, no account, nothing outside the home network.
abstract class LanNode {
  static const discoveryPort = 47321;
  static const httpPort = 47322;

  static LanNode create(AppDb db, {required String deviceName}) => impl.createLanNode(db, deviceName);

  /// Can sync here: the apps always; a browser only when this page was opened from a Prody
  /// device on the Wi-Fi (pages on the internet can't reach home devices).
  bool get supported;

  /// Can show a code and be called: the apps. A browser only calls the device it came from.
  bool get canHost;

  /// This device serves the web app to browsers on the Wi-Fi (the build includes it).
  Future<bool> servesWebApp();
  String get deviceName;
  bool get running;
  int? get port;

  Future<void> start();
  Future<void> stop();

  /// This device's addresses on the Wi-Fi (for typing in by hand).
  Future<List<String>> addresses();

  List<NearbyDevice> get nearby;
  Stream<List<NearbyDevice>> get nearbyChanges;

  /// Shows a code for 5 minutes; another device scans or types it to pair.
  String openPairing();
  void closePairing();

  /// Fires when a device paired with this one using the code shown here.
  Stream<SyncPeer> get pairedHere;

  /// Fires after another device synced with this one.
  Stream<void> get syncedHere;

  /// Pairs with the device at [host] that is showing [code].
  Future<SyncPeer> pair(String host, int port, String code);

  /// Sends our changes and receives theirs until both are up to date.
  Future<SyncResult> sync(SyncPeer peer, {required String host, required int port});
}
