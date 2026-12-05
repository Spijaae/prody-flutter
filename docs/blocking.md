# App blocking per platform

The honest summary: **Windows and Android can block for free. iPhone blocking needs a Mac to build and a paid Apple Developer account ($99/yr).** Everything else in Prody (tasks, focus timer, Flux, insights) works on all three for free.

## Windows (free)

Windows has no official "block this app" API for normal apps, so Prody watches and steps in:

- A Dart isolate (or small C++ code in `windows/runner`) polls the foreground window every 500 ms with Win32 (`GetForegroundWindow` → `GetWindowThreadProcessId` → `QueryFullProcessImageName`), through the `win32` package.
- If the exe is in the active block list during focus: minimise it (`ShowWindow(SW_MINIMIZE)`) and bring Prody's shield window to the front (D4). Optional stricter mode: end the process (`TerminateProcess`). Ask before enabling that.
- App picker: list running processes plus installed apps from the Start-menu shortcuts; the user ticks exe names (`chrome.exe`, `Discord.exe`...).
- Websites are **out of scope** for MVP (it would need admin rights to edit the hosts file or a browser extension).
- Prody must be running. Add "Start with Windows (minimised)" in Me using `launch_at_startup`.

## Android (free, no Play Store needed)

Since the app is sideloaded for personal use, Play's Accessibility policy doesn't apply, but we still show the plain-language disclosure (A5) first.

- **AccessibilityService** (`android/app/src/main/kotlin/.../BlockerService.kt`): listens for `TYPE_WINDOW_STATE_CHANGED`, reads the foreground package, and if it's blocked during focus launches Prody's shield activity (D4) on top. It's the most reliable option and needs no polling.
- Fallback if Accessibility is off: `UsageStatsManager` polling from a foreground service + `SYSTEM_ALERT_WINDOW` overlay.
- A **foreground service** with an ongoing notification ("Focus · 24:59 left") keeps the session alive; this is the Android stand-in for the Live Activity.
- Exact start times: `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM`.
- App picker: `PackageManager.getInstalledApplications` filtered to launchable apps, with icons; categories from `ApplicationInfo.category`.
- Install: `flutter run` over USB, or `flutter build apk --release` and copy the APK. Allow "install unknown apps" once.

## iPhone

### What iOS allows
- Blocking uses Apple's Screen Time APIs: **FamilyControls** (authorise + `FamilyActivityPicker`), **ManagedSettings** (shield apps), **DeviceActivity** (start/stop on a schedule without the app running), plus a **ShieldConfiguration** extension (D4 look) and a **ShieldAction** extension (button taps).
- App choices are **opaque tokens**: Prody can't see which apps you picked or read screen-time minutes. Store the selection encoded as data; show the category names Apple gives.
- The shield layout is fixed: icon, title, subtitle, two buttons, background colour.

### What it costs
| Need | Free Apple ID | Paid Developer Program ($99/yr) |
|---|---|---|
| Install your own build on your iPhone | Yes, but it expires after 7 days and must be reinstalled | Yes, valid for 1 year |
| Family Controls (blocking) capability | **No** | Yes, the development entitlement works on your own devices; Apple approval is only needed to distribute |
| Live Activities / widgets | Limited (app groups are restricted) | Yes |

### Building for iPhone from Windows
iOS apps can only be compiled on macOS with Xcode. Options:
1. **Borrow or use any Mac** (even an older one running a current macOS) for the iOS build steps only. Day-to-day development stays on Windows.
2. **Cloud Mac build**: Codemagic's free tier or GitHub Actions macOS runners can build an `.ipa`. You then install it with a free Apple ID through a sideloading tool such as Sideloadly or AltStore (7-day expiry with a free ID). This route only covers the non-blocking features unless you have the paid account.

### Free fallback for iPhone blocking (no paid account)
Use the **Shortcuts app** → Automation → "When <Instagram> is opened" → "Open URL `prody://shield?app=Instagram`" (run immediately). Prody opens its shield screen (D4) if a session is running; otherwise it closes back. It's weaker (the user can switch back), but it's free and needs no special capability. A5 on iOS should offer this as a guided setup when the Family Controls capability isn't present.

## Feature matrix (MVP)

| Feature | Windows | Android | iOS (free) | iOS (paid) |
|---|---|---|---|---|
| Tasks, timer, Flux, insights | ✓ | ✓ | ✓ | ✓ |
| Block apps during focus | ✓ (minimise + shield) | ✓ (Accessibility) | Shortcuts fallback | ✓ Screen Time |
| Scheduled auto-start, app closed | needs app running (tray) | ✓ | reminder only | ✓ DeviceActivity |
| Lock screen progress | — | ongoing notification | — | Live Activity |
