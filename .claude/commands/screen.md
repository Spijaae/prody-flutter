---
description: Build one Prody screen from its Figma node (e.g. /screen B1)
argument-hint: <screen id, e.g. B1>
---

Build screen **$ARGUMENTS**.

1. Look up $ARGUMENTS in `docs/screens.md`: node ID, route, phase and notes.
2. With the Figma MCP, call `get_screenshot` and `get_design_context` for file `2LpPHWbXeQOyy5K31kMTbu` and that node ID. Read the design note under the frame too.
3. Check `docs/PRD.md` for every rule the screen touches.
4. Build it in `lib/features/<feature>/` with existing widgets from `lib/core/widgets` and tokens from `lib/core/theme/tokens.dart`. If a widget is missing, add it to `lib/core/widgets` so other screens can reuse it. Use auto-sizing layouts (Column/Row/Padding), never absolute positions copied from Figma.
5. Wire real data through providers and repositories. Add the route in `lib/app/router.dart`.
6. Handle empty, loading and error states, plus text scaling and reduced motion.
7. Run `flutter analyze` and `flutter test`, run on Windows, compare against the Figma screenshot, fix differences, then summarise what you built and anything you couldn't match.
