# Screens (31) — Figma → routes

Figma file `2LpPHWbXeQOyy5K31kMTbu`, section `3536:3107`. Every frame is 390×844.
Read a screen with the Figma MCP: `get_design_context(fileKey, nodeId)` and `get_screenshot(fileKey, nodeId)`.

Phase = background from `docs/design-system.md` (day / night / twilight / sunset).

## A · First run

| ID | Screen | Node | Route | Phase | Notes |
|---|---|---|---|---|---|
| A1 | Welcome | `3537:3190` | `/welcome` | day | Flux introduces itself. **Replace Apple/Google buttons with one "Get started"** (no accounts). |
| A2 | Name | `3537:3239` | `/onboarding/name` | day | One auto-focused field; Flux asks in a bubble. |
| A3 | Reasons | `3537:3286` | `/onboarding/reasons` | day | Pick up to 3 pills; picked = navy tactile pill; pre-fills the first block list. |
| A4 | Meet Flux | `3537:3357` | `/onboarding/flux` | day | Bloom Flux on the sky; white sheet with three promises (sun / moon / check). |
| A5 | Allow blocking | `3537:3407` | `/onboarding/blocking` | day | Plain-language disclosure, then OS prompt. Text changes per platform (Screen Time / Accessibility / Windows helper). |
| A6 | Notifications | `3537:3468` | `/onboarding/notifications` | day | Skip adds a reminder card on Today. |
| A7 | First focus | `3537:3527` | `/onboarding/first-focus` | day | Starts a real 25-min session. |

## B · Plan the day

| ID | Screen | Node | Route | Phase | Notes |
|---|---|---|---|---|---|
| B1 | Today | `3536:3109` | `/today` | day → night after evening start | Sky header, avatar, greeting, points pill, search, "Up next" session card, colour-coded timeline, nav pill. |
| B2 | Tasks (list) | `3536:3208` | `/tasks` | day | Quick add, grouped by Today / Tomorrow / date; List/Calendar toggle. |
| B3 | Add task | `3538:3324` | `/tasks` + sheet | day | Natural-language chips; capture in under 10 s. |
| B4 | Task detail | `3538:3483` | `/tasks/:id` | day | Facts card, steps card, "Start focus · 45 min". Delete in ···. |
| B5 | Tasks calendar | `3538:3550` | `/tasks?view=calendar` | day | Week strip, hour grid, colour blocks, red now-line. |
| B6 | Today · first day | `3538:3660` | `/today` (empty) | day | Empty state + setup checklist (+50 each). |

## C · Focus

| ID | Screen | Node | Route | Phase | Notes |
|---|---|---|---|---|---|
| C1 | Focus tab | `3538:3742` | `/focus` | day | Flux resting, presets, Start, scheduled session cards. |
| C2 | Focus setup | `3538:3818` | `/focus` + sheet | day | Big numeral with − / +, presets, settings card. |
| C3 | Focus running | `3536:3316` | `/session` | night | Glow + thin white progress ring with knob, Flux 200, Geist Bold 76 timer, "Blocked" chip, hold to pause, faint clouds. Full-screen, no nav pill. |
| C4 | Break | `3540:3472` | `/session/break` | twilight | Flux with mug; "Still blocked"; end early. |
| C5 | Time's up | `3540:3516` | `/session` + sheet | night | Wrap up / Keep going (overtime 1.5×, cap 60 min). |
| C6 | Session summary | `3540:3589` | `/session/summary` | sunset | Big minutes number, inline stats, Flux progress, mark done, mood. |
| C7 | Flux grew | `3540:3655` | `/session/grew` | sunset | Confetti dots, next stage bar. |

## D · Schedule and edge cases

| ID | Screen | Node | Route | Phase | Notes |
|---|---|---|---|---|---|
| D1 | Schedule session | `3540:3699` | `/schedules/new`, `/schedules/:id` | day | Name, personal/work, time + weekdays, block list, reminder, note, heads-up. |
| D2 | Lock screen reminder | `3540:3779` | — (OS notification) | — | Local notification design reference. |
| D3 | Live Activity | `3540:3811` | — (iOS widget ext.) | night | Lock screen + Dynamic Island. iOS only, milestone 6. On Android use an ongoing notification with a chronometer; on Windows a small always-on-top mini timer is optional. |
| D4 | Blocked-app shield | `3541:3618` | `/shield` (Android/Windows), ShieldConfiguration (iOS) | night | Two buttons only. |
| D5 | Emergency exit | `3541:3648` | `/session` + sheet | night | Type "This is an emergency"; 2/week; 30-min unblock. |
| D6 | Block list | `3541:3731` | `/blocklists/:id` | day | Categories with toggles; app picker is native per OS. |
| D7 | Delete session | `3541:3814` | `/schedules/:id` + sheet | day | Type "delete focus"; red; disabled while running. |

## E · Review and rest

| ID | Screen | Node | Route | Phase | Notes |
|---|---|---|---|---|---|
| E1 | Evening reflection | `3541:3851` | `/evening` | night | Focused time, tasks done, move to tomorrow, optional line, "Wrap up the day". |
| E2 | Insights | `3541:3909` | `/insights` | day | Week/Month, big number + delta, bar chart, 3 inline stats, most blocked. |
| E3 | Me | `3541:3990` | `/me` | day | Flux home + growth, settings card (lead time, evening start, rest days, block lists, export/import). |
| E4 | Today · alerts | `3541:4082` | `/today` (state) | day | Missed session card, blocking-off card. |

## Shared parts worth reading once

- Nav pill: `3536:3185` (Today), `3536:3293` (Tasks), `3538:3795` (Focus), `3541:3967` (Insights), `3541:4059` (Me)
- Session card: `3536:3144` · Timeline block: `3536:3158` · Task card: `3536:3240`
- Quick add sheet: `3538:3454` · Focus setup sheet: `3538:3840` · Time's up sheet: `3540:3570` · Exit sheet: `3541:3702` · Delete sheet: `3541:3833`
- Flux components: `3513:1435` (moods), `3513:1485` (growth) · Brand board: `3515:1320` · Icons: `3517:1398`–`3517:1510`
