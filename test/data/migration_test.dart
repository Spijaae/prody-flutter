import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/repos.dart';

void main() {
  test('a version 1 database gains the meetings table and keeps its data', () async {
    final dir = await Directory.systemTemp.createTemp('prody_mig');
    final file = File('${dir.path}/prody.sqlite');

    // Make a v1 database: today's schema minus meetings, user_version 1.
    var db = AppDb(NativeDatabase(file));
    await TasksRepo(db).add(title: 'Kept');
    await db.customStatement('DROP TABLE meetings');
    await db.customStatement('PRAGMA user_version = 1');
    await db.close();

    db = AppDb(NativeDatabase(file));
    expect((await db.select(db.tasks).get()).single.title, 'Kept');
    final id = await MeetingsRepo(db).add(title: 'Standup', at: DateTime(2026, 1, 5), transcript: 'A: hello there everyone');
    expect((await db.select(db.meetings).getSingle()).id, id);
    // The new table is tracked for Wi-Fi sync too.
    final tracked = await db.customSelect("SELECT COUNT(*) AS n FROM sync_changes WHERE tbl = 'meetings'").getSingle();
    expect(tracked.read<int>('n'), 1);
    await db.close();
    await dir.delete(recursive: true);
  });
}
