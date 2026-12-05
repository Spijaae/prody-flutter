---
description: Run a milestone from docs/roadmap.md (e.g. /milestone M1)
argument-hint: <M0..M7>
---

Run milestone **$ARGUMENTS** from `docs/roadmap.md`.

1. Read CLAUDE.md and the docs the milestone touches. Make a task list for the milestone.
2. Work through it. For each screen, follow `.claude/commands/screen.md`.
3. Don't start the next milestone. Don't change rules in `docs/PRD.md` without asking me.
4. Finish with: `flutter analyze` clean, `flutter test` passing, and the app running on Windows. Then give me a short summary: what's done, what to try, and anything blocked (for example, needing a Mac).
