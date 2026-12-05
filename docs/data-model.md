# Data model (drift / SQLite)

All IDs are text UUIDs (so export/import across devices never collides). Times are stored as UTC `DateTime`; display in local time.

## Tables

**tasks**
| column | type | notes |
|---|---|---|
| id | text pk | |
| title | text | |
| priority | int | 1–4 |
| date | date? | the day it belongs to |
| startAt | datetime? | time block start |
| durationMin | int? | block length / default focus length |
| note | text? | |
| focusable | bool | default true |
| doneAt | datetime? | null = open |
| createdAt, updatedAt | datetime | |

**task_steps**: id, taskId → tasks, title, position, doneAt?

**schedules** (repeating scheduled focus, D1): id, name, kind (`personal`/`work`), startMinuteOfDay (int), durationMin, weekdays (bitmask Mon=1…Sun=64), blockListId → block_lists, reminderLeadMin (int, default 5), note?, enabled (bool), createdAt

**session_runs** (every actual session): id, taskId?, scheduleId?, plannedMin, startedAt, endedAt?, focusedSec (int, excludes breaks and pauses), overtimeSec, breakSec, endReason (`completed`/`stoppedEarly`/`emergencyEnd`/`capReached`/`missed`), mood? (1 hard, 2 okay, 3 great), pointsEarned (int), stateJson? (active-run snapshot for crash resume)

**emergency_uses**: id, sessionRunId, usedAt, kind (`unblock30`/`endSession`)

**block_lists**: id, name, isDefault

**block_targets**: id, blockListId, platform (`ios`/`android`/`windows`), kind (`category`/`app`), value (iOS: base64 of the opaque `FamilyActivitySelection`; Android: package name; Windows: exe name), label

**block_events**: id, sessionRunId, platform, targetLabel, category, at, (one row per blocked open; feeds "Most blocked")

**points_ledger**: id, at, amount, reason (`focus`/`overtime`/`setup:<item>`), refId?

**reflections**: date (pk), note?, wrappedAt

**settings** (single row, key-value is fine): name, reasons (json), evenStartMinute (default 1140 = 19:00), reminderLeadMin, restDays bitmask, onboardingDone, setupItemsDone (json), reducedMotionOverride?

## Derived values (computed, not stored)

- `totalFocusMin = sum(session_runs.focusedSec + overtimeSec) / 60`
- `fluxStage = FluxRules.stageFor(totalFocusMin, hasCompletedSession)`
- `pointsBalance = sum(points_ledger.amount)`
- `emergencyLeftThisWeek = 2 - count(emergency_uses where usedAt in current Mon–Sun week, kind = unblock30)`
- Insights: group `session_runs` by local day; most blocked = top `block_events.category` in range.

## Migrations

Start at `schemaVersion = 1`. Every schema change bumps the version with a drift migration and an export-format note.
