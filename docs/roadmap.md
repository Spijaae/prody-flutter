# Roadmap — build order for Claude Code

Work top to bottom. Each milestone ends runnable on Windows. Paste the prompt into Claude Code to start it.

## M0 · Project setup (½ day)
Generate the platform folders, wire packages, fonts and icons, and get an empty themed app running.

> Read CLAUDE.md and docs/. Run `flutter create . --org com.prody --platforms=windows,android,ios --project-name prody` (it keeps existing files), then delete the generated test/widget_test.dart. Add the packages with the `flutter pub add` lines in pubspec.yaml, download Lato (Light, Regular, SemiBold, Bold, Black) and DM Serif Text from Google Fonts into assets/fonts, and uncomment the fonts block in pubspec.yaml. Export the icon components (Figma 3517:1398–3517:1510) as SVG into assets/icons and the Flux component sets (3513:1435, 3513:1485) as PNG @3x into assets/flux. Make `flutter analyze` and `flutter test` pass, and run on Windows in a 420×880 window.

## M1 · Design system + shell (1–2 days)
> Build lib/core/theme/app_theme.dart and phase.dart from tokens.dart, then the shared widgets in docs/design-system.md (PrimaryButton with the tactile press, SecondaryButton, NavPill, GlassPill, FluxAvatar, FluxBubble, SkyBackground with day/night/twilight/sunset, SessionCard, TaskCard, TimelineBlock, SegmentedToggle). Set up go_router with the 5-tab StatefulShellRoute and placeholder screens. Add a hidden /dev/gallery route that shows every widget in every phase. Check each widget against its Figma node.

## M2 · Data + rules (1–2 days)
> Implement the drift database from docs/data-model.md with repositories that expose streams. Finish lib/core/rules (points, flux, emergency, quick-add parser) and make all tests in test/rules pass. Add more tests for edge cases (week boundaries, overtime cap, stage thresholds, parser phrases like "tmrw 3pm 45m p1").

## M3 · Plan the day (2–3 days)
> Build B1 Today, B6 first-day empty state with the setup checklist, B2 Tasks list, B3 quick add sheet with parsed chips, B4 task detail with steps, B5 calendar view, and E4 alert cards. Use real data from the repositories. Match Figma nodes listed in docs/screens.md.

## M4 · Focus engine (3–4 days)
> Build the session state machine in features/session (docs/architecture.md), persisted and crash-safe, using wall-clock timestamps. Build C1, C2, C3 (hold to pause), C4 break, C5 time's up with overtime and the 60-min cap, C6 summary, C7 Flux grew, D5 emergency exit with the typed phrase and the weekly allowance. Use a FakeAppBlocker for now. Write tests for the state machine.

## M5 · Blocking on Windows + Android (3–5 days)
> Implement AppBlocker over the `prody/blocker` MethodChannel. Windows: foreground-window watcher with minimise + shield window, and an exe picker. Android: AccessibilityService + shield activity + foreground service + exact alarms + app picker. Build A5 disclosure per platform, D4 shield, D6 block lists, D1 schedule form, D7 delete with "delete focus", and scheduled auto-start. Log block_events.

## M6 · iPhone (needs a Mac; blocking needs the paid account)
> Add the iOS side: FamilyControls authorisation, FamilyActivityPicker bridge, ManagedSettings shielding, DeviceActivityMonitor extension for schedules, ShieldConfiguration + ShieldAction extensions styled like D4, and a Live Activity (D3) with the live_activities package. If the Family Controls capability is missing, fall back to the Shortcuts guided setup in docs/blocking.md.

## M7 · Onboarding, review, polish (2–3 days)
> Build A1–A7 (A1 with one "Get started" button, no accounts), E1 evening reflection, E2 insights with a simple bar chart (custom painter or fl_chart), E3 Me with settings and JSON export/import. Notifications: 5-min reminder, time's up, missed. Then run an accessibility pass (tap targets, semantics labels, text scaling, reduced motion) and a visual pass against every Figma node.

## Later (not MVP)
Desktop website blocking, home-screen widgets, sync, themes for Flux, sound.
