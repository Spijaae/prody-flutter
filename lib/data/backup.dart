import 'dart:convert';

import 'db.dart';

/// Whole-database JSON export/import (Me → Export / Import). Local file only, no network.
class Backup {
  Backup(this.db);
  final AppDb db;

  static const format = 'prody-backup';
  static const version = 1;

  Future<String> exportJson() async {
    final tables = <String, Object?>{};
    for (final t in db.exportTables) {
      final rows = await db.customSelect('SELECT * FROM "${t.actualTableName}"', readsFrom: {t}).get();
      // This device's sync identity and pairing keys never leave it in a backup.
      tables[t.actualTableName] = [
        for (final r in rows)
          if (!_isSyncSetting(t.actualTableName, r.data)) r.data,
      ];
    }
    return const JsonEncoder.withIndent(' ').convert({
      'format': format,
      'version': version,
      'schema': db.schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'tables': tables,
    });
  }

  /// Replaces all data with the backup. Throws [FormatException] on a bad file.
  Future<void> importJson(String json) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      throw const FormatException("This file isn't a Prody backup.");
    }
    if (decoded is! Map || decoded['format'] != format || decoded['tables'] is! Map) {
      throw const FormatException("This file isn't a Prody backup.");
    }
    final tables = (decoded['tables'] as Map).cast<String, Object?>();
    await db.transaction(() async {
      await db.customStatement('PRAGMA defer_foreign_keys = ON');
      // Children first when deleting, parents first when inserting (exportTables is parent-first).
      for (final t in db.exportTables.reversed) {
        await db.customStatement(t.actualTableName == 'settings'
            ? "DELETE FROM settings WHERE key NOT LIKE 'sync.%'"
            : 'DELETE FROM "${t.actualTableName}"');
      }
      for (final t in db.exportTables) {
        final rows = tables[t.actualTableName];
        if (rows is! List) continue;
        final cols = t.$columns.map((c) => c.name).toSet();
        for (final r in rows.whereType<Map<String, Object?>>()) {
          if (_isSyncSetting(t.actualTableName, r)) continue;
          final entries = r.entries.where((e) => cols.contains(e.key)).toList();
          if (entries.isEmpty) continue;
          final names = entries.map((e) => '"${e.key}"').join(', ');
          final marks = List.filled(entries.length, '?').join(', ');
          await db.customStatement(
            'INSERT INTO "${t.actualTableName}" ($names) VALUES ($marks)',
            [for (final e in entries) e.value],
          );
        }
      }
    });
    // Unknown tables are ignored on purpose (forward compatibility).
  }

  static bool _isSyncSetting(String table, Map<String, Object?> row) => table == 'settings' && '${row['key']}'.startsWith('sync.');
}
