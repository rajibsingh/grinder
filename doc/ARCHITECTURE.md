# Grinder — Architecture

## Platform & Distribution
- **Stack:** Native SwiftUI application for macOS (Swift 6, macOS 27.2 SDK / Xcode 27.2).
- **Framework Strategy:** Favor native Apple frameworks (`SwiftUI`, `SwiftData`, `AppKit`, `UserNotifications`, `ServiceManagement`, `Carbon.HIToolbox`) to minimize binary size, memory footprint, CPU usage, and App Store review friction. Only introduce third-party libraries if a native solution is genuinely inadequate.
- **Distribution:** Built for **Mac App Store** distribution with **App Sandbox** (`com.apple.security.app-sandbox = true`) enabled from day one.
- **Deferred:** StoreKit 2 / post-trial monetization logic is deferred to a future milestone; keep boundaries clean so entitlement gating can be added later without refactoring core timer or storage code.

---

## Coding Principles
1. **No God Objects — Emphasize Modularity:** Every type owns a single, well-defined responsibility. Views stay declarative and thin; business rules live in focused domain services and stores.
2. **Minimized Memory & CPU Usage:**
   - **Zero idle CPU:** Cancel the timer tick task completely while paused; never run background polling loops.
   - **Drift-free wall-clock math:** Compute remaining time from a target `endDate` rather than decrementing a counter per tick, ticking at 1 Hz aligned to second boundaries only while `.running`.
   - **Scoped persistence fetches:** Query SwiftData by date range for reports/calendar months instead of loading all historical sessions into memory.
3. **Clean Code with Low Cyclomatic Complexity:**
   - Prefer small pure functions, explicit `enum` state machines (`TimerPhase`, `TimerRunState`), and protocol-injected dependencies (`Clock`, `SoundPlayer`, `NotificationClient`) so every transition is straightforward to read and unit-test.

---

## Module & Directory Structure

```text
Grinder/
├── App/
│   ├── GrinderApp.swift              # @main entry point, Window/Settings scenes, dependency wiring
│   └── AppCoordinator.swift          # Thin composition root connecting services, lifecycle, and shortcuts
├── Domain/
│   ├── Models/
│   │   ├── PomodoroTask.swift        # @Model (SwiftData): id, name, workMinutes, restMinutes, createdAt
│   │   ├── FocusSession.swift        # @Model (SwiftData): id, taskNameSnapshot, phaseRawValue,
│   │   │                             #   startedAt, endedAt, durationSeconds, wasEndedEarly, wasSkipped, notes
│   │   ├── TimerPhase.swift          # enum: .focus, .shortRest, .longRest
│   │   ├── TimerSnapshot.swift       # Codable struct for persisting paused timer state across quit/relaunch
│   │   └── HotKeyShortcut.swift      # Codable keyCode + Carbon modifiers + display string formatting
│   ├── Engine/
│   │   ├── PomodoroTimerEngine.swift # @Observable state machine: play/pause/back/fastForward/switchTask/tick
│   │   └── LongBreakTracker.swift    # Pure daily + post-long-break focus counter logic
│   └── Reports/
│       ├── ReportAggregator.swift    # Pure grouping, daily totals, and calendar-day highlighting helpers
│       └── MarkdownReportFormatter.swift # Pure GFM table + summary formatter for report export
├── Services/
│   ├── Persistence/
│   │   ├── TaskRepository.swift      # CRUD + first-launch default task seeding
│   │   ├── SessionRepository.swift   # Log focus session, date-range queries, delete session
│   │   └── TimerSnapshotStore.swift  # UserDefaults persistence for quit/relaunch state recovery
│   ├── Settings/
│   │   └── PreferencesStore.swift    # @Observable wrapper over UserDefaults (colors, sounds, long break, pin, etc.)
│   ├── System/
│   │   ├── SoundService.swift        # Discovers /System/Library/Sounds, plays alarm once & previews on select
│   │   ├── NotificationService.swift # UNUserNotificationCenter authorization & period-complete banners
│   │   ├── LaunchAtLoginService.swift# SMAppService.mainApp wrapper
│   │   ├── GlobalHotKeyService.swift # Sandboxed Carbon RegisterEventHotKey manager
│   │   ├── SystemLifecycleMonitor.swift # NSWorkspace sleep + NSApplication terminate observers
│   │   └── WindowControllerHelper.swift # NSWindow floating level, Spaces behavior, top-right placement
├── UI/
│   ├── Main/
│   │   ├── MainTimerView.swift       # Compact sticky pane: pin, task dropdown, phase + ring, controls, reports
│   │   ├── CircularProgressRing.swift# Filling progress ring + subtle MM:SS countdown below
│   │   ├── TimerControlsView.swift   # Back, Play/Pause, Fast Forward icon buttons
│   │   └── ReportsFooterView.swift   # "Today's Report" and "Past Reports" triggers
│   ├── Tasks/
│   │   ├── TaskDropdownView.swift    # HIG custom popover list with New Task… + inline Edit/Delete icons
│   │   └── TaskEditorWindowView.swift# Dedicated window for creating and editing tasks
│   ├── Reports/
│   │   ├── DayReportWindowView.swift # Shared standard window for Today's Report & any selected past date
│   │   ├── MarkdownExportSheet.swift # Sheet displaying copyable raw Markdown report table
│   │   ├── PastReportsCalendarView.swift # Lightweight month calendar highlighting active days
│   │   └── SessionRowView.swift      # Task snapshot, HH:mm–HH:mm, duration, partial/skipped badge, notes, delete
│   └── Settings/
│       ├── PreferencesView.swift     # Tabbed macOS Settings window (⌘,)
│       ├── GeneralSettingsTab.swift
│       ├── LongBreakSettingsTab.swift
│       ├── AppearanceSettingsTab.swift
│       ├── SoundsSettingsTab.swift
│       └── ShortcutsSettingsTab.swift # Interactive shortcut recorder rows
└── Resources/
    ├── Assets.xcassets
    ├── Grinder.entitlements          # com.apple.security.app-sandbox = true
    └── Info.plist
```

---

## Key Architectural Decisions

### 1. Explicit Timer State Machine (`PomodoroTimerEngine`)
- **State:** `selectedTask`, `phase` (`.focus` | `.shortRest` | `.longRest`), `runState` (`.idle` | `.running(endDate: Date)` | `.paused(remaining: TimeInterval)`), `activeFocusStartedAt: Date?`, `accumulatedElapsedSeconds: TimeInterval`.
- **Session Recording Rule:**
  - **Focus periods** record a `FocusSession` (`phase = .focus`) when elapsed ≥ 1s on natural completion (`wasEndedEarly = false`), **Fast Forward** (`wasEndedEarly = true`), or **task switch** (`wasEndedEarly = true`).
  - **Rest / Long Break periods** record a `FocusSession` (`phase = .shortRest` / `.longRest`) on natural completion (`wasSkipped = false`) or **Fast Forward** (`wasSkipped = true`, even at 0s elapsed).
  - **Session Notes** (`sessionNotes`) attach to the recorded session and are also editable afterward in Reports; `Back` (Restart) discards elapsed time without logging and preserves draft notes.
- **Dependency Injection:** Injects a `DateProvider` (`() -> Date`) and side-effect delegates (`onSessionCompleted`, `onPeriodFinished`) so the entire state machine is unit-testable with zero sleeps or flakiness.

### 2. Window Management (`WindowControllerHelper`)
- Attaches a tiny `NSViewRepresentable` bridge to the main `Window` scene to obtain its `NSWindow`:
  - Applies `level = .floating` (or `.normal` when unpinned) and `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`.
  - On first open (when no saved window frame exists), positions the compact window in the top-right corner of `NSScreen.main?.visibleFrame` with clean screen-edge inset.
  - Reactively updates window level whenever the user toggles the Pin button or the Preferences setting.
- Secondary windows (`TaskEditor`, `TodayReport`, `PastReports`, `DayReport`) use SwiftUI `Window` / `WindowGroup(id:for:)` scenes so macOS natively manages standard window behavior, deduplication by date/task ID, and keyboard focus.

### 3. Sandboxed Global Shortcuts (`GlobalHotKeyService`)
- Uses `Carbon.HIToolbox`'s `RegisterEventHotKey` / `UnregisterEventHotKey` with a single `EventHandlerUPP` installed on `GetApplicationEventTarget()`.
- Works reliably inside App Sandbox without Accessibility permissions, consumes zero polling CPU, and cleanly re-registers whenever the user edits or clears a binding in Preferences.

### 4. Local SwiftData Persistence
- Two lightweight `@Model` types: `PomodoroTask` and `FocusSession`.
- `FocusSession` stores `taskNameSnapshot: String` directly (no cascading delete or foreign-key coupling to `PomodoroTask`) so renaming or deleting a task never mutates historical reports.
- `FocusSession` indexes/filters by `startedAt` so calendar month highlighting and daily reports fetch only the relevant date interval.
