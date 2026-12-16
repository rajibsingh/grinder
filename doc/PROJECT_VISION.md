# Grinder — Project Vision & Product Specification

## Overview
Grinder is a focused, lightweight native macOS Pomodoro timer and daily time-blocking planner designed to stay quietly visible while you work, capture both timed Pomodoro sessions and untracked work across the full day, and produce complete daily and historical reports (including LLM-ready Markdown exports).

---

## 1. General Concepts

### Platform & Distribution
- **Platform:** macOS only, targeting the latest macOS release (macOS 27.2 SDK / Xcode 27.2).
- **App Presence:** Standard Dock application (no Menu Bar item).
- **Distribution:** Built for Mac App Store distribution with **App Sandbox** enabled from the start.
- **Data Storage:** Local-only persistence (no cloud sync).
- **Monetization / Trial *(Deferred)*:** Planned as a free app with a trial period. Post-trial behavior and StoreKit integration are explicitly **deferred to a future milestone**.

### Visual Design, Color System & Window Architecture
- **Style:** Modern Apple Human Interface Guidelines (HIG) with neutral tones and automatic Light/Dark mode support.
- **Shared Color Coding:**
  - **Focus Color:** Default Blue (user-configurable in Preferences → Appearance).
  - **Rest Color:** Default Green (user-configurable in Preferences → Appearance; used for Short Rest and Long Break).
  - **Pause Color:** Default Muted Amber (user-configurable in Preferences → Appearance; used to indicate mid-session pause intervals on the Planner timeline).
  - **Manual Block Style:** Consistent, less vibrant neutral fill with a **dashed border** to stay clearly distinct from Pomodoro blocks.
  - Active period highlights clearly distinguish Focus, Rest / Long Break, Paused intervals, and Manual work blocks.
- **Window Architecture & App Launch:**
  - **Main Timer Pane:** Compact, resizable pane opening by default at the **top-right corner** of the screen — large enough to read at a glance without being intrusive. **Always on Top ("Sticky")** is enabled by default (`true`), floating above other applications and visible across macOS Spaces and full-screen apps (toggleable via both the quick **Pin button** on the main pane and **Preferences**, kept in sync).
  - **Planner View Window:** Full-fledged, standard (non-floating), single-instance macOS window that **opens automatically alongside the Main Timer pane on app launch**. Also accessible anytime via a button on the Main Timer pane and the `Window` menu.
  - **Secondary Windows:** New Task / Edit Task windows, Today's Report, Past Reports (calendar), and Day Report windows open as **standard macOS windows** (non-floating).
  - **Preferences:** Opens via the standard macOS Settings window (`⌘,`).

### Shared Time Model & Session Integrity
- **Historical Integrity:** Past Pomodoro sessions store a snapshot of the task's name at recording time, so renaming or deleting a task never alters historical reports or Planner blocks.
- **Pause Interval Tracking:** Pausing mid-session stretches the session's wall-clock span rather than dropping time; each pause interval (start–end) is recorded on the session so the Planner can highlight paused bands and Reports/Exports remain complete.
- **Strict Non-Overlap:** No two blocks may overlap on the daily timeline. Manual edits clamp against neighboring blocks, and active Pomodoro sessions automatically push colliding future manual blocks forward.
- **Midnight Continuity:** Long-break focus counters reset daily at local midnight. If a pushed manual block crosses midnight (`12:00 AM`), it splits cleanly so the overflow becomes its own block starting at `12:00 AM` on the next day.

### Reports & LLM-Ready Markdown Export
Shared across the Timer and Planner, designed to capture a complete, accurate record of the user's day suitable for downstream LLM analysis. Records **Focus** sessions (completed and early-ended with elapsed > 0, including pause intervals), **Short Rest / Long Break** periods (completed or skipped via Fast Forward), and **Manual Blocks** (visible once their end time has passed, i.e., `endedAt <= now`).
- **Today's Report:**
  - Opens a standard window displaying today's Pomodoro periods and elapsed Manual Blocks inline in chronological order, clearly distinguishing Manual Blocks from Focus/Rest sessions.
  - **Daily Summary:**
    - **Total Focus** time and **Focus Sessions** count (Focus-only).
    - **Total Rest** metric (with skipped rest count when applicable).
    - **Manual / Other Work** metric (separate total duration and block count for elapsed manual blocks).
    - **Total Paused** time when mid-session pauses occurred.
  - **Row Details & Actions:**
    - **Pomodoro Rows:** Snapshotted task name, phase color dot (Focus vs. Rest color) and Rest/Long Break badge, start–end timestamps (e.g., `09:00 – 09:25`), active duration, recorded pause periods/totals (when paused), subtle `"Partial"` or `"Skipped"` badge, viewable/editable **Session Notes**, and a **Delete** action.
    - **Manual Block Rows:** Distinct manual badge/styling, activity description, start–end timestamps, duration, inline editing, and a **Delete** action (matching Focus session management in Reports).
  - **Markdown Export:** An **Export Markdown** button opens a sheet displaying the day's heading, daily totals (Focus, Rest, Manual/Other Work, and Paused), and a GitHub Flavored Markdown table (`Time`, `Task / Activity`, `Type`, `Duration`, `Status`, `Notes / Pauses`) structured for clean LLM ingestion and ready to copy in one click via **Copy All**.
- **Past Reports:**
  - Opens a standard window displaying a monthly calendar widget.
  - Days containing one or more recorded Pomodoro sessions or elapsed manual blocks are visually highlighted.
  - Clicking a highlighted day opens a standard Day Report window for that date using the same layout, summary, editing, delete actions, and Markdown export as Today's Report.

### Preferences (`⌘,`)
Organized into clean macOS Settings tabs:
- **General:** Always on top (synced with main window pin button), Launch at login, Auto-start next period (governs **Focus → Long Break** and **Rest / Long Break → Focus**; **Focus → Short Rest** always starts automatically).
- **Long Break:** Enable long breaks, duration (default 15 min), sessions before long break (default 4).
- **Appearance:** Custom Focus color (default Blue), Custom Rest color (default Green), Custom Pause color (default Muted Amber).
- **Sounds & Notifications:** Focus alarm sound (with live preview), Rest alarm sound (with live preview), Notification Center banners toggle.
- **Shortcuts:** Configurable global keyboard shortcuts with sensible `⌃⌥` defaults:
  - Play / Pause: `⌃⌥P`
  - Restart Period (Back): `⌃⌥R`
  - Fast Forward: `⌃⌥F`
  - Show / Hide Window: `⌃⌥G`
  - Toggle Always-on-Top Pin: `⌃⌥T`

---

## 2. Timer

### 1. Tasks & Task Dropdown
- Located at the top of the main pane.
- **Task Model:**
  - Task name
  - Work (Focus) duration in minutes
  - Rest duration in minutes
  - No artificial min/max duration limits (any positive integer > 0).
- **First-Launch Default:** Pre-populates a default task (e.g., `Focus`, 25 min work / 5 min rest).
- **Dropdown UX (HIG-styled custom popover):**
  - Pinned top action: **New Task…** — opens a dedicated window with an inline editable title field at the top (`New Task` placeholder, auto-focused) and per-task **Work Period** and **Rest Period** duration fields cleanly visible below it.
  - Lists all saved tasks; each row displays inline **Edit** and **Delete** icon buttons.
  - **Edit:** Opens the same task editor window with the task's name editable in the header alongside its Work Period and Rest Period fields.
  - **Delete:** Removes the task from the list. If the deleted task was active, automatically selects another task (or shows an empty prompt to create a new task if none remain).
- **Switching Tasks Mid-Session:**
  - If a Focus period is active with elapsed time > 0, ends and logs the current session with its actual elapsed duration (marked as early-ended/partial) and increments the long-break focus counter.
  - Loads the newly selected task's work/rest durations, resets to the Focus phase, and waits **paused** until Play is pressed.

### 2. Phase Indicator, Task Context, Notes & Circular Timer
- Below the task dropdown:
  - **Active Phase Card:** Highlighted with the active Focus or Rest color.
    - Displays the **active Task Name** prominently above the phase indicator so it is immediately clear which task is active.
    - **Phase Indicator:** Displays the current phase (`Focus`, `Rest`, or `Long Break`) with active color accent and long-break progress dots.
    - **Circular Progress Ring:** Next to the indicator; total circumference equals the active period's length and **fills up** as time elapses, styled with the active Focus/Rest color.
    - **Countdown Display:** Remaining time (`MM:SS`) displayed subtly underneath the circular ring.
  - **Session Notes:** A compact, subtle note field below the timer card allows jotting down what you're working on during an active session; notes are saved onto the session when it ends and can also be viewed or edited anytime in Reports.

### 3. Timer Controls & Footer
Three buttons with appropriate icons underneath the timer:
1. **Back (Restart):** Resets the current period to its full duration, stays in the same phase, discards any elapsed time and pause history for the discarded attempt (does **not** log a session), and waits paused (preserving any draft session note).
2. **Start / Pause / Resume:** Displays **Start** at the beginning of a period, **Pause** while running, and **Resume** when paused partway through.
3. **Fast Forward:** Immediately ends the current period and transitions to the next phase (`Focus → Short Rest / Long Break` or `Short Rest / Long Break → Focus`).
   - If triggered during a **Focus** period with elapsed time > 0, logs the actual elapsed focus time (and recorded pause intervals) as an early-ended (partial) session and increments the long-break focus counter.
   - If triggered during a **Rest** or **Long Break** period, logs the rest period as **Skipped** (even at 0 seconds elapsed) with any elapsed rest time.
- **Footer Actions:** Below the timer controls, quick triggers for **Planner**, **Today's Report**, and **Past Reports**.

### 4. Transitions, Long Breaks, Pauses & Lifecycle
- **Phase Auto-Start Rules:**
  - **Focus → Short Rest:** Always begins **automatically** when Focus finishes so there is never a gap between Focus and its attached Short Rest within a session block.
  - **Focus → Long Break:** Waits **paused** until explicitly started (unless **Auto-start next period** is enabled in Preferences), because Long Breaks operate across different focus tasks and appear as separate blocks.
  - **Short Rest / Long Break → Focus:** Waits **paused** until Play is pressed (on task selection, restart, or period completion) unless **Auto-start next period** is enabled in Preferences.
- **Mid-Session Pauses:** Pausing an active period records the pause interval (`pausedAt`–`resumedAt`) on the active session so the Planner timeline can stretch and shade paused intervals and Reports/Exports include complete pause metadata.
- **Long Break (Global Preference):**
  - Configurable globally in Preferences: enabled/disabled toggle, duration (default: **15 min**), and interval (default: **4** focus sessions).
  - Focus session counter resets **daily** (at local midnight / new calendar day) and **after taking a long break**.
  - Both full completed and early-ended (partial) Focus sessions count toward the long-break interval.
- **System Sleep:** Automatically pauses a running timer when the Mac goes to sleep.
- **App Quit & Relaunch:** Persists the in-progress timer state (selected task, current phase, remaining time, active session metadata, and pause history) as paused on quit and restores it exactly where the user left off upon relaunch.

### 5. Alarm Sounds & Notifications
- **Alarm Sound:**
  - Plays **once** when a timer expires.
  - Offers available macOS system sounds (`/System/Library/Sounds`).
  - **Focus end** and **Rest end** sounds are separately configurable in Preferences (defaulting to the same system sound).
  - Selecting a sound in Preferences immediately **previews** it so the user can verify their choice.
- **System Notifications:**
  - Optionally sends a macOS Notification Center banner when a period ends (configurable toggle in Preferences).

---

## 3. Planner

### 1. Timeline Layout & Scope
- **Full 24-Hour Day View:** Appointment-style vertical time-blocking timeline spanning **12:00 AM – 12:00 AM** for **Today** (single-day view for now; no business-hours restriction).
- **Initial Scroll & Current Time Indicator:** Automatically scrolls to the current time when first opened and displays a live horizontal **current time indicator** line.
- **Dual Purpose (Back-fill & Short-Term Planning):** Users can log work in **earlier/past** gaps of the day (ensuring complete daily reports for LLM analysis) as well as schedule **future** manual blocks for short-term planning (future Pomodoro sessions cannot be pre-scheduled).

### 2. Pomodoro Blocks on the Timeline
- **Focus + Short Rest Combined Block:**
  - Each Focus session and its immediately following Short Rest render as a single unified block with zero gap between them: the Focus portion in the user's **Focus color** and the Short Rest portion attached directly beneath it in the user's **Rest color**.
  - If Short Rest is skipped at 0s via Fast Forward, only the Focus portion appears.
- **Long Break Separate Block:**
  - Long Breaks render as their own distinct block in the **Rest color** with a clear Long Break indicator, since they span across different task types rather than belonging to a single task's Focus block.
- **Live Running & Projected Blocks:**
  - Currently running sessions appear live on the timeline: elapsed time renders up to "now", while the **future portion past "now" is projected out in a distinct projected/highlighted treatment**.
  - When a **Focus** session is running and a Short Rest is next, the live block immediately projects **both** the remaining Focus portion and its attached Short Rest portion beneath it. When a **Long Break** is due next, only the Focus portion projects (since Long Break requires an explicit start).
  - When a **Long Break** is running, its separate block projects out to its expected end time.
- **Mid-Session Pause Bands:**
  - Pausing mid-session stretches the block across wall-clock time (pushing the projected end forward) and renders each pause interval inline as a distinct band in the user's configured **Pause color** (default Muted Amber).
- **Read-Only Inspection:**
  - Clicking any Pomodoro block opens a **read-only** session info view/popover displaying task name, phase time ranges, active duration, pause intervals, partial/skipped status, and session notes.

### 3. Manual Time Blocks
- **Visual Style:** Distinct from Pomodoro blocks — rendered with a **dashed border** and a **less vibrant** fill so timed Focus work stands out immediately from manual entries.
- **Drag-to-Create:**
  - Users drag a selection box over any empty past or future span of the timeline to enclose the desired time period.
  - Snaps to **5-minute increments**, enforces a **5-minute minimum duration**, and clamps cleanly against neighboring blocks so overlaps cannot occur.
  - Immediately presents a text field for describing the work done/planned in that block. Leaving the field blank saves the block as **`"Untitled"`**, editable at any time.
- **Editing & Management:**
  - **Edit:** Click/double-click to edit the block's description text.
  - **Resize:** Drag the top or bottom edge in 5-minute increments (clamped against neighboring blocks, ≥ 5 minutes).
  - **Move:** Drag the block to another open slot in 5-minute increments (preventing overlap).
  - **Delete:** Delete via context menu, inline action, or `Delete` / `Backspace`.
- **Copy & Floating Snap Placement:**
  - Triggered via **right-click context menu**, **inline copy icon**, **keyboard shortcuts (`⌘C` / `⌘V`)**, or **`⌥`-drag**.
  - The newly copied block **floats over the timeline**, following the mouse cursor, and snaps only into open gaps **large enough to fit its duration** (5-minute increments). **Click** drops it into a valid gap; **`Esc`** cancels placement.

### 4. Collision Handling (Pomodoro vs. Manual Blocks)
- **No Overlapping Blocks:** The timeline enforces strict non-overlap across all Pomodoro and manual blocks.
- **Immediate Push-Forward on Pomodoro Start / Stretch:**
  - When a Pomodoro session starts (using its projected end time — Focus + attached Short Rest, or Long Break) or stretches due to pausing and collides with an upcoming manual block, the entire colliding manual block is **immediately pushed forward** to begin at the Pomodoro's projected end time.
  - **Cascade Push:** Pushing a manual block into another subsequent manual block cascades the push forward, preserving each block's duration.
  - **Midnight Split:** If a pushed manual block crosses midnight (`12:00 AM`), it splits into two blocks: the portion up to midnight remains on today's timeline, and the overflow becomes its own manual block starting at `12:00 AM` on the following day.
  - **Early End / Restart Stability:** If a Pomodoro session ends early (`Fast Forward`) or is restarted (`Back`) after pushing a manual block forward, the pushed manual block remains at its new position (the user can drag it back if desired).

---

## Deferred Items
- **Trial & Monetization:** Free app with trial period; post-trial behavior, paywall UX, and StoreKit 2 purchase flow are deferred until after core functionality is complete.
