# Grinder — Architecture

## 1. General Concepts & Shared Architecture

### Platform & Distribution
- **Stack:** Native SwiftUI application for macOS (Swift 6, macOS 27.2 SDK / Xcode 27.2).
- **Framework Strategy:** Favor native Apple frameworks (`SwiftUI`, `SwiftData`, `AppKit`, `UserNotifications`, `ServiceManagement`, `Carbon.HIToolbox`) to minimize binary size, memory footprint, CPU usage, and App Store review friction. Only introduce third-party libraries if a native solution is genuinely inadequate.
- **Distribution:** Built for **Mac App Store** distribution with **App Sandbox** (`com.apple.security.app-sandbox = true`) enabled from day one.
- **Deferred:** StoreKit 2 / post-trial monetization logic is deferred to a future milestone; keep boundaries clean so entitlement gating can be added later without refactoring core timer, planner, or storage code.

### Coding Principles
1. **No God Objects — Emphasize Modularity:** Every type owns a single, well-defined responsibility. Views stay declarative and thin; business rules live in focused domain services and stores.
2. **Minimized Memory & CPU Usage:**
   - **Zero idle CPU:** Cancel the timer tick task completely while paused; never run background polling loops.
   - **Drift-free wall-clock math:** Compute remaining time from a target `endDate` rather than decrementing a counter per tick, ticking at 1 Hz aligned to second boundaries only while `.running`.
   - **Scoped persistence fetches:** Query SwiftData by date range for reports, calendar months, and today's Planner timeline instead of loading all historical records into memory.
3. **Clean Code with Low Cyclomatic Complexity:**
   - Prefer small pure functions, explicit `enum` state machines (`TimerPhase`, `TimerRunState`), pure timeline collision/layout algorithms (`PlannerLayoutEngine`, `PlannerCollisionResolver`), and protocol-injected dependencies (`DateProvider`, `SoundPlayer`, `NotificationClient`) so every transition and layout rule is straightforward to read and unit-test.

### Module & Directory Structure

```text
Grinder/
├── App/
│   ├── GrinderApp.swift                  # @main entry point, Window/Settings scenes (Main Timer + Planner + Reports), dependency wiring
│   └── AppCoordinator.swift              # Thin composition root connecting Timer, Planner collision pushes, lifecycle, and shortcuts
├── Domain/
│   ├── Models/                           # Shared models across Timer, Planner & Reports
│   │   ├── PomodoroTask.swift            # @Model (SwiftData): id, name, workMinutes, restMinutes, createdAt
│   │   ├── FocusSession.swift            # @Model (SwiftData): id, taskNameSnapshot, phaseRawValue,
│   │   │                                 #   startedAt, endedAt, durationSeconds, wasEndedEarly, wasSkipped,
│   │   │                                 #   notes, pauseIntervalsData, linkedFocusSessionID (for Focus + Short Rest grouping)
│   │   ├── PauseInterval.swift           # Codable struct: startedAt, endedAt
│   │   ├── ManualTimeBlock.swift         # @Model (SwiftData): id, title, startedAt, endedAt, createdAt
│   │   ├── TimerPhase.swift              # enum: .focus, .shortRest, .longRest
│   │   ├── TimerSnapshot.swift           # Codable struct for persisting paused timer state + pause intervals across quit/relaunch
│   │   ├── RGBAColor.swift               # Codable color helper for Focus, Rest, and Pause preferences
│   │   └── HotKeyShortcut.swift          # Codable keyCode + Carbon modifiers + display string formatting
│   ├── Engine/                           # Timer domain
│   │   ├── PomodoroTimerEngine.swift     # @Observable state machine: play/pause/back/fastForward/switchTask/tick + pause tracking
│   │   └── LongBreakTracker.swift        # Pure daily + post-long-break focus counter logic
│   ├── Planner/                          # Planner domain (pure, unit-testable)
│   │   ├── PlannerTimelineBuilder.swift  # Groups Focus + attached Short Rest into unified blocks, Long Breaks separately, live projections & pause bands
│   │   ├── PlannerCollisionResolver.swift# Pure 5-min snapping, boundary clamping, gap-fit validation, cascade push-forward & midnight split
│   │   └── PlannerTimelineItem.swift     # Immutable display models for completed/projected Pomodoro blocks & manual blocks
│   └── Reports/                          # Shared reporting & LLM export domain
│       ├── ReportAggregator.swift        # Pure chronological merging (Focus, Rest, elapsed Manual Blocks), daily totals (incl. Paused & Manual)
│       └── MarkdownReportFormatter.swift # Pure LLM-ready GFM table + summary formatter (incl. Manual blocks & pause intervals)
├── Services/
│   ├── Persistence/
│   │   ├── TaskRepository.swift          # CRUD + first-launch default task seeding
│   │   ├── SessionRepository.swift       # Log focus/rest sessions (with pauses), date-range queries, update notes, delete
│   │   ├── ManualBlockRepository.swift   # CRUD + date-range queries + batch push/midnight-split updates for ManualTimeBlock
│   │   └── TimerSnapshotStore.swift      # UserDefaults persistence for quit/relaunch state recovery
│   ├── Settings/
│   │   └── PreferencesStore.swift        # @Observable wrapper over UserDefaults (Focus/Rest/Pause colors, sounds, long break, pin, etc.)
│   ├── System/
│   │   ├── SoundService.swift            # Discovers /System/Library/Sounds, plays alarm once & previews on select
│   │   ├── NotificationService.swift     # UNUserNotificationCenter authorization & period-complete banners
│   │   ├── LaunchAtLoginService.swift    # SMAppService.mainApp wrapper
│   │   ├── GlobalHotKeyService.swift     # Sandboxed Carbon RegisterEventHotKey manager
│   │   ├── SystemLifecycleMonitor.swift  # NSWorkspace sleep + NSApplication terminate observers
│   │   └── WindowControllerHelper.swift  # NSWindow floating level, Spaces behavior, top-right placement
├── UI/
│   ├── Main/                             # Timer UI
│   │   ├── MainTimerView.swift           # Compact sticky pane: pin, task dropdown, phase + ring, controls, footer
│   │   ├── CircularProgressRing.swift    # Filling progress ring + subtle MM:SS countdown below
│   │   ├── TimerControlsView.swift       # Back, Play/Pause, Fast Forward icon buttons
│   │   └── ReportsFooterView.swift       # "Planner", "Today's Report", and "Past Reports" triggers
│   ├── Tasks/                            # Timer task management UI
│   │   ├── TaskDropdownView.swift        # HIG custom popover list with New Task… + inline Edit/Delete icons
│   │   └── TaskEditorWindowView.swift    # Dedicated window for creating and editing tasks
│   ├── Planner/                          # Planner UI
│   │   ├── PlannerWindowView.swift       # Full 24h (12am–12am) scrollable day view, auto-scroll to now, live current-time line
│   │   ├── PlannerTimelineCanvasView.swift# Drag-to-create selection box, floating copy-snap overlay, keyboard shortcuts (⌘C/⌘V/Esc/Delete)
│   │   ├── PomodoroBlockView.swift       # Unified Focus + Short Rest block (or separate Long Break), pause bands, projected future styling
│   │   ├── PomodoroSessionInspectorPopover.swift # Read-only session details popover on Pomodoro block click
│   │   └── ManualBlockView.swift         # Dashed less-vibrant block with resize handles, move drag, inline edit, copy/delete & context menu
│   ├── Reports/                          # Shared Reports UI
│   │   ├── DayReportWindowView.swift     # Shared standard window for Today's Report & any selected past date
│   │   ├── MarkdownExportSheet.swift     # Sheet displaying LLM-ready copyable raw Markdown report
│   │   ├── PastReportsCalendarView.swift # Lightweight month calendar highlighting days with sessions or elapsed manual blocks
│   │   └── SessionRowView.swift          # Unified row rendering for Focus/Rest sessions (with pauses) & Manual blocks (edit/delete)
│   └── Settings/                         # Shared Preferences UI
│       ├── PreferencesView.swift         # Tabbed macOS Settings window (⌘,)
│       ├── GeneralSettingsTab.swift
│       ├── LongBreakSettingsTab.swift
│       ├── AppearanceSettingsTab.swift   # Focus, Rest, and Pause color pickers
│       ├── SoundsSettingsTab.swift
│       └── ShortcutsSettingsTab.swift    # Interactive shortcut recorder rows
└── Resources/
    ├── Assets.xcassets
    ├── Grinder.entitlements              # com.apple.security.app-sandbox = true
    └── Info.plist
```

### Shared Window Management & Persistence
- **Window Scenes (`GrinderApp` & `WindowControllerHelper`):**
  - **Main Timer Window:** Uses an `NSViewRepresentable` bridge to configure `.floating` level (or `.normal` when unpinned), `[.canJoinAllSpaces, .fullScreenAuxiliary]`, and initial top-right screen placement.
  - **Planner Window:** Dedicated single-instance standard SwiftUI `Window` scene that opens automatically on app launch alongside the Main Timer pane, and is also reachable from the Main Timer footer and `Window` menu.
  - **Secondary Windows:** `TaskEditor`, `TodayReport`, `PastReports`, and `DayReport` use standard SwiftUI `Window` / `WindowGroup(id:for:)` scenes.
- **Sandboxed Global Shortcuts (`GlobalHotKeyService`):** Uses `Carbon.HIToolbox`'s `RegisterEventHotKey` / `UnregisterEventHotKey` with zero polling CPU and no Accessibility permission required.
- **Local SwiftData Persistence:**
  - Three lightweight `@Model` types: `PomodoroTask`, `FocusSession` (with snapshot name, pause intervals, and optional `linkedFocusSessionID` pairing Short Rest to its Focus session), and `ManualTimeBlock`.
  - Queries filter by date intervals on `startedAt` / `endedAt` so Planner rendering, daily reports, and calendar highlighting only load relevant records.
- **Unified Reporting & LLM Export (`ReportAggregator` & `MarkdownReportFormatter`):**
  - Merges completed/partial `FocusSession` rows and elapsed `ManualTimeBlock` rows (`endedAt <= now`) chronologically.
  - Computes distinct daily totals for Focus, Rest, Manual/Other Work, and Paused time, emitting clean GFM Markdown tables with pause interval annotations tailored for downstream LLM analysis.

---

## 2. Timer Architecture

### Explicit Timer State Machine (`PomodoroTimerEngine`)
- **State:** `selectedTask`, `phase` (`.focus` | `.shortRest` | `.longRest`), `runState` (`.idle` | `.running(endDate: Date)` | `.paused(remaining: TimeInterval)`), `activePeriodStartedAt: Date?`, `activePauseStartedAt: Date?`, `recordedPauseIntervals: [PauseInterval]`, `accumulatedElapsedSeconds: TimeInterval`, `lastCompletedFocusSessionID: UUID?`.
- **Phase Auto-Start Rules:**
  - **Focus → Short Rest:** Always transitions directly into `.running` (auto-start) and links the Short Rest session to `lastCompletedFocusSessionID` so Focus + Short Rest appear seamlessly attached with no gap.
  - **Focus → Long Break:** Transitions to `.idle` (explicit Start required) unless `autoStartNextPeriod` is enabled in Preferences.
  - **Short Rest / Long Break → Focus:** Transitions to `.idle` unless `autoStartNextPeriod` is enabled in Preferences.
- **Pause Interval Tracking:**
  - Entering `.paused` during an active period records `activePauseStartedAt = now`; resuming closes the interval into `recordedPauseIntervals`.
  - On period completion, Fast Forward, or task switch, any open pause interval is closed at `now` and persisted on the `FocusSession`; `Back` (Restart) discards elapsed time and pause history without logging while preserving draft notes.
- **Session Recording Rule:**
  - **Focus periods** record a `FocusSession` (`phase = .focus`) when elapsed ≥ 1s on natural completion (`wasEndedEarly = false`), **Fast Forward** (`wasEndedEarly = true`), or **task switch** (`wasEndedEarly = true`).
  - **Rest / Long Break periods** record a `FocusSession` (`phase = .shortRest` / `.longRest`) on natural completion (`wasSkipped = false`) or **Fast Forward** (`wasSkipped = true`, even at 0s elapsed).
- **Dependency Injection:** Injects `DateProvider` (`() -> Date`) and side-effect callbacks (`onSessionCompleted`, `onPeriodFinished`, `onProjectedEndChanged`) so the entire engine is deterministically unit-testable.

---

## 3. Planner Architecture

### Pure Timeline Assembly (`PlannerTimelineBuilder`)
- Builds today's 24-hour (`00:00` – `24:00`) immutable block list from:
  1. Persisted `FocusSession` records for today — pairing each Focus session with its linked Short Rest into a single visual `PomodoroBlock` (Focus segment + attached Short Rest segment + inline Pause bands), while keeping Long Breaks as standalone blocks.
  2. Live state from `PomodoroTimerEngine` — rendering elapsed time up to `now`, active pause bands (stretching wall-clock end while paused), and projected future segments (Focus + upcoming attached Short Rest when Short Rest is next, or Focus-only when Long Break is next; or Long Break when active).
  3. Persisted `ManualTimeBlock` records for today.

### Pure Collision, Snapping & Push-Forward Engine (`PlannerCollisionResolver`)
- **5-Minute Grid & Non-Overlap Invariants:**
  - Drag-to-create, move, and resize snap to 5-minute intervals, enforce a 5-minute minimum duration, and clamp strictly against neighboring occupied ranges (both Pomodoro and manual blocks).
  - **Floating Copy Snap:** Given a copied block's duration and cursor timestamp, locates valid open gaps of length ≥ duration and snaps the preview only into fitting slots (`click` commits, `Esc` cancels).
- **Immediate Push-Forward & Midnight Split:**
  - Invoked by `AppCoordinator` whenever a Pomodoro session starts or its projected end advances due to pausing (`onProjectedEndChanged`).
  - Finds any manual block intersecting `[activeStart, projectedEnd]`, pushes it forward to start at `projectedEnd`, and cascades forward through any subsequent colliding manual blocks while preserving durations.
  - When a pushed block's `endedAt` crosses local midnight (`24:00`), splits it into `[startedAt, midnight]` (today) and `[midnight, overflowEnd]` (persisted as a new `ManualTimeBlock` for the next day).

### Live View Updates & Efficiency (`PlannerWindowView`)
- Scrolls to the current time on first appearance (`ScrollViewReader`).
- Updates the current-time indicator and live projected block smoothly without background polling when the Planner window is closed (lightweight `TimelineView` cadence while visible).
- Pomodoro blocks present a read-only `PomodoroSessionInspectorPopover` on click; manual blocks support inline text editing (`"Untitled"` fallback on blank), edge resizing, drag moving, right-click context menus, inline copy/delete actions, `⌘C`/`⌘V`, `⌥`-drag, and `Delete`/`Backspace`.
