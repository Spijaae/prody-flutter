# Architecture

## Folders

```
lib/
  main.dart                 # bootstraps DB, notifications, window size (Windows), ProviderScope
  app/
    app.dart                # MaterialApp.router + theme
    router.dart             # go_router; StatefulShellRoute for 5 tabs; full-screen /session
  core/
    theme/ tokens.dart  app_theme.dart  phase.dart     # tokens, ThemeData, day/night phase
    rules/ points.dart  flux.dart  emergency.dart  quick_add_parser.dart   # pure Dart + tests
    widgets/                # PrimaryButton, NavPill, GlassPill, FluxAvatar, FluxBubble, SessionCard...
  data/
    db.dart                 # drift database + tables
    repositories/           # tasks_repo, sessions_repo, schedules_repo, blocklists_repo, settings_repo
  platform/
    app_blocker.dart        # interface + MethodChannel impl
    notifications.dart      # local notifications + scheduling
    live_activity.dart      # iOS only (milestone 6)
  features/
    onboarding/  today/  tasks/  focus/  session/  schedules/  blocklists/  insights/  me/  evening/
      <feature>_screen.dart  <feature>_controller.dart (Riverpod Notifier)  widgets/
```

## Layers

`Screen (widget)` → reads `Controller (Notifier)` → calls `Repository` (drift) and `rules/*` (pure) → `platform/*` for OS work.

- Rules never import Flutter. They take plain values (minutes, dates) and return plain values, so they can be unit-tested.
- Repositories expose `Stream`s (drift `watch()`), so screens update live.
- The **session engine** (`features/session/session_controller.dart`) is the heart: a state machine

```
idle → running ⇄ paused
running → break → running
running → timeUp → (wrapUp → summary) | (overtime → summary at cap or on stop)
running → emergencyUnblock(30 min) → running
any → ended(reason: completed | stoppedEarly | emergencyEnd | capReached)
```

It persists the active run to the DB every 15 s and on every transition, so a crash or OS kill can resume. Time is always computed from stored timestamps, never by counting ticks.

## Blocker interface

```dart
abstract class AppBlocker {
  Future<BlockerStatus> status();            // notSupported | needsPermission | ready
  Future<bool> requestPermission();          // shows OS flow after our disclosure (A5)
  Future<List<BlockTarget>> pickApps();      // native picker (iOS FamilyActivityPicker, Android app list, Windows exe list)
  Future<void> startBlocking(BlockPlan plan); // targets + session name + note + endsAt
  Future<void> pauseBlocking(Duration d);    // emergency unblock
  Future<void> stopBlocking();
  Stream<BlockEvent> events();               // "blocked app X at t" → Insights "most blocked"
}
```

Channel name: `prody/blocker`. Each platform implements the same methods. On a platform where something is unavailable, return `notSupported` and the UI explains it. Details per OS are in `docs/blocking.md`.

## Scheduling

- Scheduled sessions are stored as rules (weekdays + time). At app start and at midnight, the next 7 days of occurrences are expanded and local notifications are scheduled (reminder at lead time; start at start time).
- Android: `AlarmManager` exact alarm (via `flutter_local_notifications` exact scheduling) wakes the foreground service to start blocking even if the app is closed.
- iOS: `DeviceActivitySchedule` starts shielding at the time without the app running (milestone 5).
- Windows: the app must be running (it can start minimised to the tray at login: optional toggle in Me).

## Data portability

Me → Export writes one JSON file (all tables, schema version). Import replaces local data after a typed confirmation. That's how the owner moves data between the PC and phones without a server.
