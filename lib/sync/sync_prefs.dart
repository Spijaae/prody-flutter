import 'dart:convert';


import '../data/db.dart';
import '../data/repos.dart' show newId;

/// A device this one is paired with.
class SyncPeer {
  const SyncPeer({
    required this.id,
    required this.name,
    required this.secret,
    this.host,
    this.port,
    this.sentUpTo = 0,
    this.gotUpTo = 0,
    this.lastSyncAt,
  });

  final String id;
  final String name;

  /// Base64 key both devices got when pairing.
  final String secret;

  /// Last address it was seen at on the Wi-Fi.
  final String? host;
  final int? port;

  /// Sync cursors: our last change log position sent to it, and its last one we received.
  final int sentUpTo;
  final int gotUpTo;
  final DateTime? lastSyncAt;

  List<int> get key => base64.decode(secret);

  SyncPeer copyWith({String? name, String? host, int? port, int? sentUpTo, int? gotUpTo, DateTime? lastSyncAt}) => SyncPeer(
        id: id,
        name: name ?? this.name,
        secret: secret,
        host: host ?? this.host,
        port: port ?? this.port,
        sentUpTo: sentUpTo ?? this.sentUpTo,
        gotUpTo: gotUpTo ?? this.gotUpTo,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'secret': secret,
        'host': host,
        'port': port,
        'sentUpTo': sentUpTo,
        'gotUpTo': gotUpTo,
        'lastSyncAt': lastSyncAt?.millisecondsSinceEpoch,
      };

  static SyncPeer fromJson(Map<String, Object?> m) => SyncPeer(
        id: m['id']! as String,
        name: m['name']! as String,
        secret: m['secret']! as String,
        host: m['host'] as String?,
        port: m['port'] as int?,
        sentUpTo: (m['sentUpTo'] as int?) ?? 0,
        gotUpTo: (m['gotUpTo'] as int?) ?? 0,
        lastSyncAt: m['lastSyncAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['lastSyncAt']! as int),
      );
}

/// Sync identity and paired devices, kept in the per-device settings table (never synced).
class SyncPrefs {
  SyncPrefs(this.db);
  final AppDb db;

  static const _idKey = 'sync.deviceId';
  static const _peersKey = 'sync.peers';

  Future<String?> _get(String k) async => (await (db.select(db.settings)..where((s) => s.key.equals(k))).getSingleOrNull())?.value;
  Future<void> _put(String k, String v) => db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: k, value: v));

  Future<String> deviceId() async {
    final cur = await _get(_idKey);
    if (cur != null) return jsonDecode(cur) as String;
    final id = newId();
    await _put(_idKey, jsonEncode(id));
    return id;
  }

  Future<List<SyncPeer>> peers() async {
    final raw = await _get(_peersKey);
    if (raw == null) return const [];
    return [for (final m in jsonDecode(raw) as List) SyncPeer.fromJson((m as Map).cast<String, Object?>())];
  }

  Stream<List<SyncPeer>> watchPeers() => (db.select(db.settings)..where((s) => s.key.equals(_peersKey))).watchSingleOrNull().map((r) =>
      r == null ? const [] : [for (final m in jsonDecode(r.value) as List) SyncPeer.fromJson((m as Map).cast<String, Object?>())]);

  Future<void> savePeer(SyncPeer p) async {
    final all = [...(await peers()).where((x) => x.id != p.id), p];
    await _put(_peersKey, jsonEncode([for (final x in all) x.toJson()]));
  }

  Future<void> forget(String id) async {
    final all = (await peers()).where((x) => x.id != id).toList();
    await _put(_peersKey, jsonEncode([for (final x in all) x.toJson()]));
  }
}
