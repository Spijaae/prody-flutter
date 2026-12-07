# Prody — notes for Claude Code

Prody is a calm day planner and focus timer. You plan the day, start a focus session, and the apps you chose are blocked until it ends. A cloud companion called **Flux** grows with your total focus time and never shrinks.

This is a **personal build**. It runs on the owner's own Windows PC, Android phone and iPhone. It will not be published to any store. All data stays on the device and everything must use free tools only. There is no backend, no account and no analytics.

## Stack (decided — do not change without asking)

| Concern | Choice |
|---|---|
| App | Flutter (stable channel), Dart 3, one codebase for `windows`, `android`, `ios`, plus a limited `web` build (no blocking) |
| State | `flutter_riverpod` (code-gen not required; plain providers are fine) |
| Navigation | `go_router` with a `StatefulShellRoute` for the 5 tabs |
| Storage | `drift` + `drift_flutter` (SQLite on every platform) |
| Notifications | `flutter_local_notifications` |
| Windows window | `window_manager` (phone-sized default window, always-on-top during focus is optional) |
| iOS Live Activity | `live_activities` package plus a small Swift widget extension (milestone 6) |
| Fonts | Lato + DM Serif Text, **bundled** in `assets/fonts` (OFL); never fetched at runtime |

Platform-specific blocking lives behind one Dart interface (`AppBlocker`), implemented natively per platform through a `MethodChannel`. See `docs/architecture.md` and `docs/blocking.md`.

## Where things are

- `docs/PRD.md` — product rules: points, Flux, emergency exit, scheduling and deletion. **These rules are the spec.** If code and PRD disagree, the PRD wins. Ask before changing a rule.
- `docs/design-system.md` — tokens, the day/night phases, components and how to build the tactile button.
- `docs/screens.md` — all 31 screens with their Figma node IDs, routes and build notes.
- `docs/architecture.md` — folders, layers, data flow and the blocker interface.
- `docs/data-model.md` — tables and the derived values.
- `docs/blocking.md` — what each OS allows, and what is free or needs paid accounts.
- `docs/roadmap.md` — milestones in order, each with a ready prompt.
- `lib/core/theme/tokens.dart` — the design tokens as code. Use these and never hard-code colours.
- `lib/core/rules/` — pure-Dart rule engine (points, Flux, emergency allowance). It has unit tests.

## Design source

- Figma file key: `2LpPHWbXeQOyy5K31kMTbu`
- Final design section: `3536:3107` ("Prody v5 · iteration 1, refined")
- To build a screen, read its node with the Figma MCP (`get_design_context` / `get_screenshot`) using the node ID from `docs/screens.md`. Treat the Figma output as a **reference**: rebuild it with our widgets and tokens, and never paste absolute positions.
- The mock data in Figma (Akash, Rhea, "Design System") is placeholder content. Real data comes from the database.

## Working rules

1. Follow `docs/roadmap.md` in order. Finish a milestone, run the checks, then stop and summarise.
2. Keep UI and logic apart. Widgets read providers; rules live in `lib/core/rules` as pure functions with tests.
3. Every colour, radius, shadow and text style comes from `tokens.dart` / `AppTheme`.
4. Reuse components (`PrimaryButton`, `GlassPill`, `SessionCard`, `TaskCard`, `FluxAvatar`, `NavPill`) and never copy-paste screen chunks.
5. Calm UI: one primary action per screen, no extra cards, badges, gradients or labels beyond the Figma screen.
6. Accessibility: minimum tap target 44×44, text scales with the system setting, every icon button has a tooltip/semantics label, and honour reduced motion.
7. Platform code goes in `windows/runner`, `android/app/src/main/kotlin`, and `ios/Runner` (plus extensions). Guard every call with a platform check and a graceful "not supported here" state.
8. Never add an internet call, an analytics SDK, or a paid service. The one network exception is **sync between the owner's own devices on the local Wi-Fi** (M10): LAN only, paired with a code, never through a server. "AI" features run on the device (rules, or a local model like whisper.cpp).

## Commands

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # drift code-gen
flutter analyze
flutter test
./tool/bundle_web.sh         # before a release apk/windows build: zips the web app in, so the app serves it on the Wi-Fi
flutter run -d windows        # fastest dev loop
flutter run -d <android-id>   # phone via USB debugging
```

iOS builds need macOS + Xcode (see `docs/blocking.md` → "Building for iPhone from Windows").

## Definition of done (every milestone)

- `flutter analyze` has no errors or warnings.
- `flutter test` passes.
- The screen matches its Figma node at 390×844 in light/night as specified.
- It runs on Windows. Android/iOS are checked when the milestone touches them.
