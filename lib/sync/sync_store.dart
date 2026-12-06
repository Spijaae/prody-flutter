import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/db.dart';

/// One row change, as it travels between devices.
class RowChange {
  const RowChange({required this.table, required this.pk, required this.at, required this.deleted, this.row, this.seq = 0});

  final String table;
  final String pk;

  /// When the change was made, ms since epoch (on the device that made it).
  final int at;
  final bool deleted;

  /// Position in the sending device's change log (its sync cursor; not a time).
  final int seq;

  /// Column → value, exactly as stored in SQLite. Null when [deleted].
  final Map<String, Object?>? row;

  Map<String, Object?> toJson() => {'t': table, 'k': pk, 'at': at, 's': seq, if (deleted) 'd': 1, if (row != null) 'r': row};

  static RowChange fromJson(Map<String, Object?> m) => RowChange(
        table: m['t']! as String,
        pk: m['k']! as String,
        at: m['at']! as int,
        deleted: m['d'] == 1,
        seq: (m['s'] as int?) ?? 0,
        row: (m['r'] as Map?)?.cast<String, Object?>(),
      );
}

/// Change tracking and last-write-wins merge for sync over Wi-Fi (PRD 7, roadmap M10).
///
/// SQLite triggers stamp every insert, update and delete of a synced table into
/// `sync_changes` (table, key, time, deleted, seq). `seq` only grows on this device and is
/// the cursor ("send me what changed after 120"), so clocks that disagree can't make a
/// device skip changes; `at` (wall time) only decides which of two edits wins.
/// Sending = reading the changes after the peer's cursor, with the current row. Receiving = for each change, keep it
/// only if it is newer than ours for that row; triggers are switched off while applying,
/// so a received change keeps its original time and isn't sent back as new.
abstract final class SyncStore {
  /// Synced tables in dependency order (parents first) and their primary key column.
  /// Settings are per device and never synced.
  static const tables = <String, String>{
    'tasks': 'id',
    'task_steps': 'id',
    'schedules': 'id',
    'block_lists': 'id',
    'block_targets': 'id',
    'session_runs': 'id',
    'emergency_uses': 'id',
    'block_events': 'id',
    'points_ledger': 'id',
    'reflections': 'date',
    'meetings': 'id',
  };

  static const _now = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";
  static const _on = '(SELECT applying FROM sync_flag) = 0';
  static const _next = '(SELECT COALESCE(MAX(seq), 0) + 1 FROM sync_changes)';

  /// Creates the change table, the switch and the triggers, and stamps existing rows
  /// so they go out on the first sync. Safe to run more than once.
  static Future<void> install(AppDb db) async {
    await db.customStatement('CREATE TABLE IF NOT EXISTS sync_changes ('
        'tbl TEXT NOT NULL, pk TEXT NOT NULL, at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0, '
        'seq INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (tbl, pk))');
    await db.customStatement('CREATE INDEX IF NOT EXISTS sync_changes_seq ON sync_changes (seq)');
    await db.customStatement('CREATE TABLE IF NOT EXISTS sync_flag (applying INTEGER NOT NULL)');
    await db.customStatement('INSERT INTO sync_flag (applying) SELECT 0 WHERE NOT EXISTS (SELECT 1 FROM sync_flag)');
    for (final MapEntry(key: t, value: k) in tables.entries) {
      for (final (op, ref, del) in [('INSERT', 'NEW', 0), ('UPDATE', 'NEW', 0), ('DELETE', 'OLD', 1)]) {
        await db.customStatement('CREATE TRIGGER IF NOT EXISTS sync_${t}_${op.toLowerCase()} AFTER $op ON $t '
            'WHEN $_on BEGIN '
            'INSERT INTO sync_changes (tbl, pk, at, deleted, seq) VALUES (\'$t\', CAST($ref.$k AS TEXT), $_now, $del, $_next) '
            'ON CONFLICT (tbl, pk) DO UPDATE SET at = excluded.at, deleted = excluded.deleted, seq = excluded.seq; '
            'END');
      }
      await db.customStatement('INSERT OR IGNORE INTO sync_changes (tbl, pk, at, deleted, seq) '
          'SELECT \'$t\', CAST($k AS TEXT), $_now, 0, $_next - 1 + ROW_NUMBER() OVER () FROM $t '
          'WHERE CAST($k AS TEXT) NOT IN (SELECT pk FROM sync_changes WHERE tbl = \'$t\')');
    }
  }

  /// Changes after cursor [since] (a seq on this device), oldest first, with their rows.
  /// A focus session that is still running stays here until it ends.
  static Future<List<RowChange>> changesSince(AppDb db, int since, {int limit = 2000}) async {
    final rows = await db.customSelect(
      'SELECT tbl, pk, at, deleted, seq FROM sync_changes WHERE seq > ? ORDER BY seq LIMIT ?',
      variables: [Variable.withInt(since), Variable.withInt(limit)],
    ).get();
    final out = <RowChange>[];
    for (final r in rows) {
      final t = r.read<String>('tbl');
      final pk = r.read<String>('pk');
      final at = r.read<int>('at');
      final seq = r.read<int>('seq');
      final key = tables[t];
      if (key == null) continue;
      if (r.read<int>('deleted') == 1) {
        out.add(RowChange(table: t, pk: pk, at: at, deleted: true, seq: seq));
        continue;
      }
      final row = await db.customSelect('SELECT * FROM $t WHERE CAST($key AS TEXT) = ?', variables: [Variable.withString(pk)]).getSingleOrNull();
      if (row == null) continue; // deleted after stamping; its delete stamp follows
      if (t == 'session_runs' && row.data['ended_at'] == null) continue;
      out.add(RowChange(table: t, pk: pk, at: at, deleted: false, row: row.data, seq: seq));
    }
    return out;
  }

  /// Applies [changes] from another device, last write wins per row. Returns how many were applied.
  static Future<int> apply(AppDb db, List<RowChange> changes) async {
    if (changes.isEmpty) return 0;
    final order = tables.keys.toList();
    // Parents before children for inserts; children before parents for deletes.
    final sorted = [...changes]..sort((a, b) {
        if (a.deleted != b.deleted) return a.deleted ? 1 : -1;
        final ia = order.indexOf(a.table), ib = order.indexOf(b.table);
        return a.deleted ? ib.compareTo(ia) : ia.compareTo(ib);
      });
    var applied = 0;
    await db.transaction(() async {
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      await db.customStatement('UPDATE sync_flag SET applying = 1');
      try {
        for (final c in sorted) {
          final key = tables[c.table];
          if (key == null) continue;
          final mine = await db.customSelect('SELECT at FROM sync_changes WHERE tbl = ? AND pk = ?',
              variables: [Variable.withString(c.table), Variable.withString(c.pk)]).getSingleOrNull();
          if (mine != null && mine.read<int>('at') >= c.at) continue;
          if (c.deleted) {
            await db.customStatement('DELETE FROM ${c.table} WHERE CAST($key AS TEXT) = ?', [c.pk]);
          } else {
            final row = c.row!;
            final known = await _columns(db, c.table);
            final cols = row.keys.where(known.contains).toList();
            if (!cols.contains(key)) continue;
            final updates = cols.where((k) => k != key).map((k) => '$k = excluded.$k').join(', ');
            await db.customStatement(
              'INSERT INTO ${c.table} (${cols.join(', ')}) VALUES (${List.filled(cols.length, '?').join(', ')}) '
              'ON CONFLICT ($key) DO ${updates.isEmpty ? 'NOTHING' : 'UPDATE SET $updates'}',
              [for (final k in cols) row[k]],
            );
          }
          await db.customStatement(
            'INSERT INTO sync_changes (tbl, pk, at, deleted, seq) VALUES (?, ?, ?, ?, $_next) '
            'ON CONFLICT (tbl, pk) DO UPDATE SET at = excluded.at, deleted = excluded.deleted, seq = excluded.seq',
            [c.table, c.pk, c.at, c.deleted ? 1 : 0],
          );
          applied++;
        }
        // A child whose parent was deleted here (a step of a task removed on this device)
        // would fail the foreign key at commit; the delete wins, so drop the orphan.
        for (final r in await db.customSelect('PRAGMA foreign_key_check').get()) {
          await db.customStatement('DELETE FROM ${r.read<String>('table')} WHERE rowid = ?', [r.read<int>('rowid')]);
        }
      } finally {
        await db.customStatement('UPDATE sync_flag SET applying = 0');
      }
    });
    // Drift's streams don't see raw SQL writes; tell them every synced table changed.
    if (applied > 0) {
      db.notifyUpdates({for (final t in db.allTables) if (tables.containsKey(t.actualTableName)) TableUpdate.onTable(t)});
    }
    return applied;
  }

  static final _columnCache = <String, Set<String>>{};
  static Future<Set<String>> _columns(AppDb db, String table) async => _columnCache[table] ??=
      {for (final r in await db.customSelect('PRAGMA table_info($table)').get()) r.read<String>('name')};

  static String encode(List<RowChange> changes) => jsonEncode([for (final c in changes) c.toJson()]);
  static List<RowChange> decode(String s) =>
      [for (final m in (jsonDecode(s) as List)) RowChange.fromJson((m as Map).cast<String, Object?>())];
}
