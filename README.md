# Prody

Calm day planner + focus timer with app blocking and a growing cloud called Flux. A personal build for Windows, Android and iPhone, written in Flutter. All data stays on your devices.

## Start here (on your Windows PC)

1. **Install the tools (all free)**
   - Git for Windows
   - Flutter SDK (stable). Add `flutter\bin` to PATH, then run `flutter doctor`.
   - Visual Studio 2022 Community with the "Desktop development with C++" workload (for Windows builds)
   - Android Studio (for the Android SDK and the phone driver). Accept licences with `flutter doctor --android-licenses`.
   - Turn on **Developer Mode** in Windows settings (Flutter plugins need symlinks).
   - Claude Code.
2. **Unzip this folder**, e.g. to `C:\dev\prody`, and open a terminal there.
3. **Connect the Figma MCP to Claude Code** so it can read the designs:
   ```
   claude mcp add --transport http figma https://mcp.figma.com/mcp
   ```
   Then run `claude`, type `/mcp`, and sign in to Figma.
4. **Start Claude Code** in the folder and paste the M0 prompt from `docs/roadmap.md`. Or use the slash commands in `.claude/commands`:
   - `/milestone M0` runs a milestone from the roadmap
   - `/screen B1` builds one screen from its Figma node
5. **Run it:** `flutter run -d windows`. For your Android phone, turn on USB debugging, plug it in, and run `flutter run`.

## iPhone
Building for iPhone needs a Mac (or a cloud Mac), and real app blocking on iPhone needs the paid Apple Developer Program. Everything else works without it. Read `docs/blocking.md` before milestone M6.

## What's inside
- `CLAUDE.md` — instructions Claude Code reads automatically
- `docs/` — product rules, design system, screen map with Figma IDs, architecture, data model, blocking, roadmap
- `lib/core/theme/tokens.dart` — design tokens from the v5 Figma
- `lib/core/rules/` — points, Flux, emergency exit and quick-add rules with tests
