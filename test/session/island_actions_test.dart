import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/session_machine.dart';
import 'package:prody/data/db.dart';
import 'package:prody/data/providers.dart';
import 'package:prody/data/settings_repo.dart';
import 'package:prody/features/session/session_controller.dart';
import 'package:prody/platform/app_blocker.dart';

import '../flows/focus_flow_test.dart' show FakeBlocker;

class _IslandBlocker extends FakeBlocker {
  final taps = <(String, DateTime)>[];
  @override
  Future<List<(String, DateTime)>> takeIslandActions() async {
    final out = List.of(taps);
    taps.clear();
    return out;
  }

  @override
  Future<void> updateOngoing({
    required String title,
    required DateTime endsAt,
    required String status,
    DateTime? countTo,
    int progress = 0,
    String? line,
    String? sub,
  }) async =>
      calls.add('island:$status');
}

void main() {
  late AppDb db;
  late _IslandBlocker blocker;
  late ProviderContainer c;
  var now = DateTime(2026, 12, 6, 10);

  setUp(() {
    db = AppDb(NativeDatabase.memory());
    blocker = _IslandBlocker();
    c = ProviderContainer(overrides: [
      dbProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue(const AppSettings(onboardingDone: true)),
      appBlockerProvider.overrideWithValue(blocker),
    ]);
    c.read(sessionProvider.notifier).clock = () => now;
  });

  tearDown(() async {
    c.dispose();
    await db.close();
  });

  test('island pause then resume apply at their tap times and re-sync blocking', () async {
    final ctl = c.read(sessionProvider.notifier);
    await ctl.start(title: 'Deep work', minutes: 25);
    blocker.calls.clear();

    // Paused from the island at 10:05, Prody looked at it at 10:12.
    blocker.taps.add(('pause', DateTime(2026, 12, 6, 10, 5)));
    now = DateTime(2026, 12, 6, 10, 12);
    await ctl.applyIslandActions();
    final s = c.read(sessionProvider)!;
    expect(s.phase, SessionPhase.paused);
    expect(s.focusedSec(now), 5 * 60, reason: 'focus stopped counting at the tap, not when Prody noticed');
    expect(blocker.calls, containsAllInOrder(['pause', 'island:paused']));

    blocker.taps.add(('resume', DateTime(2026, 12, 6, 10, 15)));
    now = DateTime(2026, 12, 6, 10, 16);
    await ctl.applyIslandActions();
    expect(c.read(sessionProvider)!.phase, SessionPhase.running);
    expect(c.read(sessionProvider)!.focusedSec(now), 6 * 60);
    expect(blocker.calls.last, 'island:focus');
    expect(blocker.calls, contains('resume'));
  });

  test('island break runs 5 minutes and unblocks', () async {
    final ctl = c.read(sessionProvider.notifier);
    await ctl.start(title: 'Deep work', minutes: 25);
    blocker.taps.add(('break5', now.add(const Duration(minutes: 3))));
    now = now.add(const Duration(minutes: 4));
    await ctl.applyIslandActions();
    final s = c.read(sessionProvider)!;
    expect(s.phase, SessionPhase.onBreak);
    expect(s.breakRemainingSec(now), 4 * 60);
    expect(blocker.calls, contains('pause'));
  });

  test('taps the session rules do not allow are ignored', () async {
    final ctl = c.read(sessionProvider.notifier);
    await ctl.start(title: 'Deep work', minutes: 25);
    blocker.taps.add(('endBreak', now.add(const Duration(minutes: 1))));
    now = now.add(const Duration(minutes: 2));
    await ctl.applyIslandActions();
    expect(c.read(sessionProvider)!.phase, SessionPhase.running);
  });
}
