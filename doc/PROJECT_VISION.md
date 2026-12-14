# Grinder — Project Vision & Product Specification

## Overview
Grinder is a focused, lightweight native macOS Pomodoro timer designed to stay quietly visible while you work, track your focus sessions, and give you clean daily and historical reports.

---

## Platform & Distribution
- **Platform:** macOS only, targeting the latest macOS release (macOS 27.2 SDK / Xcode 27.2).
- **App Presence:** Standard Dock application (no Menu Bar item).
- **Distribution:** Built for Mac App Store distribution with **App Sandbox** enabled from the start.
- **Data Storage:** Local-only persistence (no cloud sync).
- **Monetization / Trial *(Deferred)*:** Planned as a free app with a trial period. Post-trial behavior and StoreKit integration are explicitly **deferred to a future milestone**.

---

## Visual Design & Window Behavior
- **Style:** Modern Apple Human Interface Guidelines (HIG) with neutral tones and automatic Light/Dark mode support.
- **Color Coding:**
  - **Focus Color:** Default Blue (user-configurable in Preferences).
  - **Rest Color:** Default Green (user-configurable in Preferences).
  - Active period highlights clearly distinguish Focus vs. Rest (and Long Break).
- **Main Pane Layout & Positioning:**
  - Single compact, resizable pane that opens by default at the **top-right corner** of the user's screen — large enough to read at a glance without being intrusive.
  - **Always on Top ("Sticky"):** Enabled by default (`true`), keeping the window floating above other applications and visible across macOS Spaces and full-screen apps. Toggleable via both a quick **Pin button** on the main pane and the corresponding **Preferences** setting (kept in sync).
- **Secondary Windows:**
  - New Task / Edit Task windows, Today's Report, Past Reports (calendar), and Day Report windows open as **standard macOS windows** (non-floating).
  - Preferences opens via the standard macOS Settings window (`⌘,`).

---

## Core Features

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
  - **Historical Integrity:** Past session reports store a snapshot of the task's name at recording time, so renaming or deleting a task never alters historical reports.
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

### 3. Timer Controls
Three buttons with appropriate icons underneath the timer:
1. **Back (Restart):** Resets the current period to its full duration, stays in the same phase, discards any elapsed time (does **not** log a session), and waits paused (preserving any draft session note).
2. **Start / Pause / Resume:** Displays **Start** at the beginning of a period, **Pause** while running, and **Resume** when paused partway through.
3. **Fast Forward:** Immediately ends the current period and transitions to the next phase (`Focus → Rest/Long Break` or `Rest/Long Break → Focus`).
   - If triggered during a **Focus** period with elapsed time > 0, logs the actual elapsed focus time as an early-ended (partial) session and increments the long-break focus counter.
   - If triggered during a **Rest** or **Long Break** period, logs the rest period as **Skipped** (even at 0 seconds elapsed) with any elapsed rest time.

### 4. Transitions, Long Breaks & Lifecycle
- **Auto-Start:** By default, periods wait **paused** until Play is clicked (on task selection, restart, or period completion). Users can enable **Auto-start next period** in Preferences.
- **Long Break (Global Preference):**
  - Configurable globally in Preferences: enabled/disabled toggle, duration (default: **15 min**), and interval (default: **4** focus sessions).
  - Focus session counter resets **daily** (at local midnight / new calendar day) and **after taking a long break**.
  - Both full completed and early-ended (partial) Focus sessions count toward the long-break interval.
- **System Sleep:** Automatically pauses a running timer when the Mac goes to sleep.
- **App Quit & Relaunch:** Persists the in-progress timer state (selected task, current phase, remaining time, active session metadata) as paused on quit and restores it exactly where the user left off upon relaunch.

### 5. Alarm Sounds & Notifications
- **Alarm Sound:**
  - Plays **once** when a timer expires.
  - Offers available macOS system sounds (`/System/Library/Sounds`).
  - **Focus end** and **Rest end** sounds are separately configurable in Preferences (defaulting to the same system sound).
  - Selecting a sound in Preferences immediately **previews** it so the user can verify their choice.
- **System Notifications:**
  - Optionally sends a macOS Notification Center banner when a period ends (configurable toggle in Preferences).

### 6. Reports
Located in a section below the timer controls on the main pane. Records both **Focus** sessions (completed and early-ended with elapsed > 0) and **Rest / Long Break** periods (completed or skipped via Fast Forward).
- **Today's Report:**
  - Opens a standard window displaying today's Focus and Rest periods inline in chronological order.
  - **Daily Summary:** Shows **Total Focus** time and **Focus Sessions** count (Focus-only), plus a separate **Total Rest** metric (with skipped rest count when applicable).
  - **Session Row:** Displays snapshotted task name, phase color dot (Focus vs. Rest color) and Rest/Long Break badge, start–end timestamps (e.g., `09:00 – 09:25`), duration, subtle `"Partial"` or `"Skipped"` badge, viewable/editable **Session Notes**, and a **Delete** action.
  - **Markdown Export:** An **Export Markdown** button opens a sheet displaying the day's heading, daily Focus/Rest totals, and a GitHub Flavored Markdown table (`Time`, `Task`, `Type`, `Duration`, `Status`, `Notes`) ready to select and copy (or copy in one click via **Copy All**).
- **Past Reports:**
  - Opens a standard window displaying a monthly calendar widget.
  - Days containing one or more recorded sessions are visually highlighted.
  - Clicking a highlighted day opens a standard report window for that date using the same layout, summary, note editing, and delete actions as Today's Report.

### 7. Preferences (`⌘,`)
Organized into clean macOS Settings tabs:
- **General:** Always on top (synced with main window pin button), Launch at login, Auto-start next period.
- **Long Break:** Enable long breaks, duration (default 15 min), sessions before long break (default 4).
- **Appearance:** Custom Focus color (default Blue), Custom Rest color (default Green).
- **Sounds & Notifications:** Focus alarm sound (with live preview), Rest alarm sound (with live preview), Notification Center banners toggle.
- **Shortcuts:** Configurable global keyboard shortcuts with sensible `⌃⌥` defaults:
  - Play / Pause: `⌃⌥P`
  - Restart Period (Back): `⌃⌥R`
  - Fast Forward: `⌃⌥F`
  - Show / Hide Window: `⌃⌥G`
  - Toggle Always-on-Top Pin: `⌃⌥T`

---

## Deferred Items
- **Trial & Monetization:** Free app with trial period; post-trial behavior, paywall UX, and StoreKit 2 purchase flow are deferred until after v1 core functionality is complete.

