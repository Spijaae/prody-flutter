# Prody — product rules (PRD)

Personal build, MVP. Audience: the owner, an adult who plans in the morning and focuses in long blocks. Platforms: Windows, Android, iOS.

## 1. Core loop

1. **Plan** the day: add tasks, give them a priority and optionally a time block.
2. **Focus**: start a session now or let a scheduled one start on time. The chosen apps are blocked.
3. **Earn**: points per focus minute; Flux grows with total focus time.
4. **Review**: in the evening, wrap up the day and roll unfinished tasks to tomorrow.

## 2. Tasks

- Fields: title, priority P1–P4, optional date, optional time block (start + duration), optional steps (subtasks), optional note, `focusable` (shows a play button), done/undone.
- Priority maps to the Eisenhower matrix and is shown as a coloured bar plus words, never a colour alone:

| P | Meaning | Colour token |
|---|---|---|
| P1 | Do now | `red` |
| P2 | Schedule | `orange` |
| P3 | Later / delegate | `blue` |
| P4 | Someday | `sub` (grey) |

- Quick add parses natural language into chips the user can tap to fix (B3): `tomorrow 3pm 45m p1 Design System` → date, time, duration, priority, title. The parser is local and rule-based (no AI service).
- Deleting a task: from the ··· menu, with a confirmation that names the task. No typed phrase is needed for tasks.
- "Move to tomorrow" (E1) moves the date to tomorrow and keeps everything else.

### 2.1 Suggestions for tomorrow (E1)
Worked out **on the device** with plain rules (no AI service, no network), from the last four weeks of tasks and focus. Shown on the evening screen as "For tomorrow", at most **6**, each with one line saying why:

| Kind | When | Why line | Ticked by default |
|---|---|---|---|
| Carry over | Open task dated today | "2 of 4 steps done · next: Colours", "Started today · 25 min in", or "Not done today" | P1/P2, or started |
| Overdue | Open task dated before today | "Overdue by 3 days" | P1/P2 |
| Habit | Same title done on 4+ of the last 7 days, or on 2+ earlier days with tomorrow's weekday | "You've done this 5 of the last 7 days" / "You usually do this on Tuesdays" | 5+ of 7 days, or 3+ same weekdays |
| Follow-up | Task done today starting with draft, write, design, call, meet, meeting with, interview, submit, apply for | "Follows "Draft launch email", done today" → "Review launch email" | No |

- Ranking: kind (carry over > overdue > habit > follow-up), then priority, then started work.
- Nothing already on tomorrow's list (same title, case-insensitive) is suggested.
- The ticked total is kept to a **usual day**: the average focus on days you focused in the last 14 days. Lower-ranked ticks are dropped until it fits (at least one stays). The line reads "About 1h 45m ticked · you usually focus 2h".
- Carry-overs keep their remaining time (the planned length scaled by open steps).
- If tomorrow is a rest day, suggestions show but nothing is ticked.
- **Wrap up** applies the ticks: existing tasks move to tomorrow (time block kept), new ones (habits, follow-ups) are created for tomorrow. The button says how many: "Wrap up · plan 3 for tomorrow".

### 2.2 Task reminders
- A task with a **start time** gets one notification, the reminder lead time before it starts (default 5 min): "Write report in 5 min · 10:00–10:30". Inside the lead window, or with a lead of 0, it comes at the start: "Time for Write report".
- Tasks without a time, done tasks and tasks more than 7 days away get none. Editing the time moves the reminder; deleting or finishing the task removes it. Tasks from Wi-Fi sync are reminded on every device.
- Tapping it opens the task. Reminders come on their own channel ("Task reminders"), so they can be silenced apart from focus.
- They fire from the OS alarm, so they arrive with Prody closed. **Me → Notifications** shows "On · Test", "Off · Fix" or "May be late · Fix" (exact alarms or battery saving in the way); tapping fixes the first problem, or sends a test now plus one scheduled 30 s later.

## 3. Focus sessions

### 3.1 Starting
- **Start now** from the Focus tab (C1/C2) or a task's play button (B4). Presets: 25, 45, 60, 90 min; custom 5–180 min in 5-minute steps.
- **Scheduled** sessions (D1): name, personal/work, start time, duration, weekdays, block list, reminder lead time, note to self.
- A notification arrives **5 minutes before** a scheduled session (lead time set in Me: 0, 5, 10, 15). If it isn't tapped, the session **starts silently on time** with blocking on.

### 3.2 Running (C3)
- Shows task name, current step, a progress ring, the time left, the end time and a "Blocked" chip with the block-list name.
- Pausing is **deliberately hard**, because an open-ended pause is the easiest way out of a session:
  1. **Press and hold** the pause button: **3 s** for the first pause in a session, **+2 s** for each earlier pause, at most 9 s. The caption changes as the ring fills ("Keep holding…", "Flux is still focusing", "Really leave now?"). Letting go drains the ring.
  2. The hold opens **"Leave Flux now?"** (sad Flux). It says what pausing costs ("You're 18 min in, 40% of the way. Pausing unblocks 13 apps until you come back.", plus "This would be your 2nd pause" when it applies) and asks **why**: Something urgent / Water or bathroom / I'm tired / Got distracted.
  3. **Keep focusing** is the primary button. **Pause anyway** stays locked until a reason is picked and a wait runs out: **10 s**, +5 s per earlier pause, at most 30 s.
  4. "Water or bathroom" and "I'm tired" offer **Take a 5 min break instead** (apps come back on their own). "Got distracted" says the pull usually passes.
  - The island has **no Pause button** (a one-tap pause would skip all of this); it keeps "Break 5 min", and "Resume" while paused.
  - No points are taken and Flux never shrinks; the cost is friction and honesty, not a penalty. The pause count is kept with the session.
- A paused session **unblocks apps** until the user resumes and shows how long it has been paused ("Paused 3:12 · Flux is waiting"). If Prody is closed while paused, blocking returns after 3 hours at the latest.
- **Breaks** (C4): the user picks the length (default 5 min). Apps are **unblocked during a break** and blocked again when it ends, even if Prody is closed. "End break early" returns to focus. When a break runs out, a **"Break's over"** notification comes, and time's up is scheduled again for the new end.

### 3.3 Ending
- At planned end the app **always notifies** (C5): "Wrap up" or "Keep going".
- **Overtime** ("Keep going"): minutes past the plan earn **1.5×** points, **capped at +60 minutes** of overtime. At the cap the session ends automatically, so nobody stays locked out by mistake.
- **Summary** (C6): minutes focused, three inline stats (points, blocks prevented, steps done), Flux progress, "Mark done" for the linked task, optional mood (Hard / Okay / Great).
- If Flux crosses a stage, show **Flux grew** (C7) after the summary.

### 3.4 Emergency exit (D5)
- Available while a session runs, from the ··· button.
- **2 uses per week** (weeks start Monday, local time). The sheet shows the trade in plain words: "2 → 1 left this week · apps unblock for 30 min · points kept".
- The user must type **`This is an emergency`** exactly (case-insensitive, trimmed).
- Effect: blocking pauses for **30 minutes** and the session timer keeps running; blocking returns after 30 min if the session is still running. No points are lost; no penalty.
- The same sheet offers **End session**: it ends now and the minutes already focused still count.
- At 0 uses left, the button is disabled with the date it resets.

### 3.5 Blocked-app shield (D4)
- Title by category ("Short videos can wait"), subtitle `<N> minutes into <session>. Your note: <note>`.
- Buttons: **Back to focus** (primary) and **I really need it** (opens the emergency exit in Prody).
- On iOS the shield must fit Apple's fixed layout: icon, title, subtitle, two buttons and a background colour.

### 3.6 Schedules: delete (D7)
- Deleting a scheduled session requires typing **`delete focus`**. The sheet says what is lost (future occurrences) and what stays (history, points, Flux).
- Not available while that session is running (button disabled with the reason).

### 3.7 Missed sessions (E4)
- A session is **missed** when its start time passed but it couldn't run (device off, blocking permission off, app killed). Today shows a calm one-line card: "Missed 14:00 Deep work · Reschedule". No penalty.
- If blocking permission is off, Today shows "Blocking is off · Fix" (deep link to the right OS setting).

## 4. Points

| Event | Points |
|---|---|
| Focus | `floor(minutes × 10 / 25)` → 10 per 25 min, pro-rated |
| Overtime | Overtime minutes × 1.5 at the same rate, overtime capped at 60 min |
| Setup checklist item done (B6) | +50 each (one time): add 3 tasks, allow blocking, allow notifications, set a block list, schedule a session |
| Emergency exit | 0 change (points kept) |

Points are shown on Today (pill, top right). They are a feel-good counter only and buy nothing in the MVP.

## 5. Flux

- Grows by **total focus minutes, ever**. It never shrinks or dies, and rest days are safe.
- Stages (4):

| # | Stage | Reached at |
|---|---|---|
| 1 | Seed (egg) | install |
| 2 | Sprout | first completed session (any length ≥ 5 min) |
| 3 | Flux | 10 h total |
| 4 | Bloom | 50 h total |

- Moods (art variants): idle, focused (in orb), resting (mug, on breaks), sleeping (night/evening), happy (summary), proud (grew).
- Role: hero on onboarding, focus and rewards; small companion avatar everywhere else. It speaks in DM Serif Text in a speech bubble, at most one bubble per screen.

## 6. Rest days

- The user picks up to **2 rest days per week** in Me (default Sat + Sun off: none chosen).
- On a rest day scheduled sessions don't auto-start, no reminders fire, and no "missed" cards appear.

## 7. Time of day ("mode changes with the day")

| Phase | When | Used by |
|---|---|---|
| Day (sky) | default, planning screens | Today, Tasks, Insights, Me, onboarding |
| Night | any running focus session; and after evening start (default 19:00, set in Me) | C3, C5, D5, E1; Today switches to night after evening start |
| Twilight | breaks | C4 |
| Sunset | session summary | C6, C7 |

## 8. Onboarding (A1–A7)

Welcome → Name → Reasons (pick up to 3 distraction types; they pre-fill the first block list) → Meet Flux → Allow blocking (plain-language disclosure first, then the OS prompt) → Notifications (skipping adds a card on Today) → First focus (25 min; Flux hatches when it ends; "Later" goes to Today).

**Change from Figma:** A1 shows Apple/Google sign-in. This build has **no accounts**, so A1 has one primary button, "Get started", and no Terms/Privacy links.

## 9. Insights (E2)

- Week / Month toggle. Big number = focused time with change vs last period.
- One bar chart (focus per day), three inline stats (sessions, avg length, tasks done), "Most blocked" category.
- Counts only come from Prody's own data (sessions, its own block events). iOS does not give apps the user's screen time, so never show "time saved from Instagram".

## 10. Out of scope (MVP)

Accounts, cloud sync or cloud backup (devices sync over home Wi-Fi only, section 11), social features, leaderboards, paid tiers, AI services (suggestions and notes run on the device), website blocking on desktop, widgets (except the iOS Live Activity in milestone 6). A **manual JSON export/import** in Me is in scope so data can move between devices by hand.

## 11. Devices and sync

- **Apps:** Android and Windows have everything. The **web app** has tasks, focus timer, Flux and insights, but can't block apps or notify. It runs two ways:
  - **From your own device** (the way to sync in a browser): the Windows and Android apps serve the web app on the Wi-Fi at `http://<device address>:47322`. A browser there pairs with that device and syncs whenever the page is open. Its data lives in that browser, per address (if the device's address changes, pair again).
  - **On GitHub Pages:** works anywhere, but a page on the internet can't reach home devices, so it keeps its own data. Its Sync screen explains how to open Prody from a device instead.
- **Sync over Wi-Fi** (Me → Sync over Wi-Fi). No cloud, no account; both devices on the same network with Prody open.
  - **Pairing by QR:** one device taps **Show QR code**: a QR plus a 6-digit code (valid 5 minutes, used once, closed after 5 wrong tries) and, when the build includes the web app, the browser address. The other device either:
    - taps **Scan QR code** (phones; the camera image is decoded on the phone and never kept or sent), or
    - is a phone without Prody: its camera app opens the link in the browser, which pairs on its own, or
    - types the code: a browser on the device's address, a device listed under **Nearby**, or **Type a code or link instead** (address and code, or the pasted link).
  - Each pair gets its own random key. A browser is called "Browser on Windows PC" (etc.); the app never calls it, the browser calls in.
  - **What syncs:** tasks and steps, schedules, block lists, finished focus sessions, points, emergency uses, block events, evening notes, meeting notes. **Not synced:** per-device settings (name, evening time, Start with Windows, blocking permission). A session still running stays on its device until it ends.
  - **Conflicts:** the most recent edit of a row wins; a delete wins over an older edit; a step whose task was deleted is dropped.
  - **When:** right after pairing, on **Sync now**, when Prody opens or comes back to the front, and every 10 minutes while open.
  - Traffic is encrypted with the pair's key (AES-GCM; in a browser on plain http this runs in Dart, since Web Crypto needs https). Backups never include the sync identity or keys.
  - Each device keeps its own default block list, so after the first sync there can be two; delete the one you don't want.

## 12. Meeting notes

- **Where:** Me → Meeting notes. One primary action, **New notes**.
- **Input:** a transcript, pasted or opened from a file (`.txt`, `.vtt` from Zoom/Teams/Meet, `.srt`). "Name: words" lines, WebVTT voices and SRT are read; timestamps are ignored.
- **Made on the device by rules** (no model, no network):
  - **Speakers:** share of words per person.
  - **Summary:** 2–4 sentences that share the most content words with the rest of the meeting (not questions, not decisions or action items).
  - **Decided:** sentences like "we decided / agreed / let's go with…".
  - **Action items:** "I'll… / I'm going to… / let me…" (owner: the speaker), "can you… ?" / "please…" (owner: whoever answers next), "we need to… / next step…" (no owner). Due words become a date: today, tomorrow, end of week, next week, a weekday (the next one; today's name means a week from today).
- **Mine:** an item is yours when the owner matches your first name in Me, or the transcript has no speakers and you said "I'll…". Yours start ticked.
- **Add N to tasks:** each ticked item becomes a task due on its date (or today), priority 2 if due within 2 days, with the note `From "<meeting>": <sentence>`. An item is added once; it shows as added afterwards.
- **Recording live calls** on Windows (system audio + mic, transcribed on the device by whisper.cpp) is milestone M11b; until then, use the call app's own transcript.
