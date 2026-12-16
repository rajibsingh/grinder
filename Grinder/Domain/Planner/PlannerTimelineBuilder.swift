import Foundation

/// Pure builder that transforms persisted sessions and any live timer projection
/// into unified 24-hour Planner Pomodoro blocks (Focus + attached Short Rest,
/// separate Long Breaks, inline Pause bands, and projected future tails).
enum PlannerTimelineBuilder {
    static func buildPomodoroBlocks(
        forDay dayDate: Date,
        now: Date,
        sessions: [FocusSessionRecord],
        liveProjection: LiveTimerProjection?,
        calendar: Calendar = .current
    ) -> [PlannerPomodoroBlock] {
        let dayStart = calendar.startOfDay(for: dayDate)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return []
        }
        let dayBounds = TimeRange(start: dayStart, end: dayEnd)

        let sorted = sessions.sorted { $0.startedAt < $1.startedAt }
        let focusSessions = sorted.filter { $0.phase == .focus }
        let shortRestSessions = sorted.filter { $0.phase == .shortRest }
        let longBreakSessions = sorted.filter { $0.phase == .longRest }

        // Pair each completed Focus session with its attached Short Rest (explicit link first, then contiguous fallback).
        var attachedRestByFocusID: [UUID: FocusSessionRecord] = [:]
        var consumedRestIDs: Set<UUID> = []

        for rest in shortRestSessions {
            if let linkedID = rest.linkedFocusSessionID,
               focusSessions.contains(where: { $0.id == linkedID }),
               attachedRestByFocusID[linkedID] == nil {
                attachedRestByFocusID[linkedID] = rest
                consumedRestIDs.insert(rest.id)
            }
        }

        for focus in focusSessions where attachedRestByFocusID[focus.id] == nil {
            if let contiguousRest = shortRestSessions.first(where: { rest in
                !consumedRestIDs.contains(rest.id)
                    && rest.linkedFocusSessionID == nil
                    && rest.taskNameSnapshot == focus.taskNameSnapshot
                    && abs(rest.startedAt.timeIntervalSince(focus.endedAt)) <= 2.0
            }) {
                attachedRestByFocusID[focus.id] = contiguousRest
                consumedRestIDs.insert(contiguousRest.id)
            }
        }

        // Check if an active live Short Rest projection belongs to an already-completed Focus session from today.
        var consumedLiveProjection = false
        let liveRestAttachedFocusID: UUID? = {
            guard let live = liveProjection, live.phase == .shortRest else { return nil }
            if let linked = live.linkedFocusSessionID,
               focusSessions.contains(where: { $0.id == linked }) {
                return linked
            }
            return focusSessions.last(where: { focus in
                attachedRestByFocusID[focus.id] == nil
                    && focus.taskNameSnapshot == live.taskName
                    && abs(live.startedAt.timeIntervalSince(focus.endedAt)) <= 2.0
            })?.id
        }()

        var blocks: [PlannerPomodoroBlock] = []

        // 1. Focus sessions (with optional attached completed or live Short Rest).
        for focus in focusSessions {
            var segments = carveSegments(
                idPrefix: "focus-\(focus.id.uuidString)",
                start: focus.startedAt,
                end: focus.endedAt,
                baseKind: .focus,
                pauses: focus.pauseIntervals,
                now: now,
                allowProjection: false
            )

            var attachedRest: FocusSessionRecord?
            var attachedLive: LiveTimerProjection?
            var isLive = false
            var isPaused = false

            if let rest = attachedRestByFocusID[focus.id] {
                attachedRest = rest
                if rest.endedAt > rest.startedAt {
                    segments.append(
                        contentsOf: carveSegments(
                            idPrefix: "rest-\(rest.id.uuidString)",
                            start: rest.startedAt,
                            end: rest.endedAt,
                            baseKind: .shortRest,
                            pauses: rest.pauseIntervals,
                            now: now,
                            allowProjection: false
                        )
                    )
                }
            } else if liveRestAttachedFocusID == focus.id, let live = liveProjection {
                consumedLiveProjection = true
                attachedLive = live
                isLive = true
                isPaused = live.isPaused
                segments.append(
                    contentsOf: carveSegments(
                        idPrefix: "live-rest-\(focus.id.uuidString)",
                        start: live.startedAt,
                        end: live.projectedPhaseEnd,
                        baseKind: .shortRest,
                        pauses: live.pauseIntervals,
                        now: now,
                        allowProjection: true
                    )
                )
            }

            if let block = makeClampedBlock(
                id: "pomodoro-\(focus.id.uuidString)",
                taskName: focus.taskNameSnapshot,
                isLongBreak: false,
                isLive: isLive,
                isPaused: isPaused,
                segments: segments,
                bounds: dayBounds,
                focusSession: focus,
                shortRestSession: attachedRest,
                longBreakSession: nil,
                liveProjection: attachedLive
            ) {
                blocks.append(block)
            }
        }

        // 2. Unpaired completed Short Rests (with positive duration).
        for rest in shortRestSessions where !consumedRestIDs.contains(rest.id) && rest.endedAt > rest.startedAt {
            let segments = carveSegments(
                idPrefix: "rest-\(rest.id.uuidString)",
                start: rest.startedAt,
                end: rest.endedAt,
                baseKind: .shortRest,
                pauses: rest.pauseIntervals,
                now: now,
                allowProjection: false
            )
            if let block = makeClampedBlock(
                id: "rest-\(rest.id.uuidString)",
                taskName: rest.taskNameSnapshot,
                isLongBreak: false,
                isLive: false,
                isPaused: false,
                segments: segments,
                bounds: dayBounds,
                focusSession: nil,
                shortRestSession: rest,
                longBreakSession: nil,
                liveProjection: nil
            ) {
                blocks.append(block)
            }
        }

        // 3. Completed Long Breaks (always separate blocks).
        for longBreak in longBreakSessions where longBreak.endedAt > longBreak.startedAt {
            let segments = carveSegments(
                idPrefix: "long-\(longBreak.id.uuidString)",
                start: longBreak.startedAt,
                end: longBreak.endedAt,
                baseKind: .longBreak,
                pauses: longBreak.pauseIntervals,
                now: now,
                allowProjection: false
            )
            if let block = makeClampedBlock(
                id: "long-\(longBreak.id.uuidString)",
                taskName: "Long Break",
                isLongBreak: true,
                isLive: false,
                isPaused: false,
                segments: segments,
                bounds: dayBounds,
                focusSession: nil,
                shortRestSession: nil,
                longBreakSession: longBreak,
                liveProjection: nil
            ) {
                blocks.append(block)
            }
        }

        // 4. Live projection (Focus with projected attached Short Rest, standalone Short Rest, or Long Break).
        if !consumedLiveProjection, let live = liveProjection {
            var segments: [PlannerBlockSegment] = []
            let isLongBreak = live.phase == .longRest
            let baseKind: PlannerSegmentKind
            switch live.phase {
            case .focus: baseKind = .focus
            case .shortRest: baseKind = .shortRest
            case .longRest: baseKind = .longBreak
            }

            segments.append(
                contentsOf: carveSegments(
                    idPrefix: "live-\(live.phase.rawValue)",
                    start: live.startedAt,
                    end: live.projectedPhaseEnd,
                    baseKind: baseKind,
                    pauses: live.pauseIntervals,
                    now: now,
                    allowProjection: true
                )
            )

            // Option B: When Focus is running and Short Rest is due next, project the attached Short Rest too.
            if live.phase == .focus, let restDuration = live.attachedShortRestDuration, restDuration > 0 {
                let restStart = live.projectedPhaseEnd
                let restEnd = live.projectedFullEnd
                if restEnd > restStart {
                    segments.append(
                        PlannerBlockSegment(
                            id: "live-attached-short-rest",
                            kind: .shortRest,
                            start: restStart,
                            end: restEnd,
                            isProjected: true
                        )
                    )
                }
            }

            if let block = makeClampedBlock(
                id: "live-active-session",
                taskName: isLongBreak ? "Long Break" : live.taskName,
                isLongBreak: isLongBreak,
                isLive: true,
                isPaused: live.isPaused,
                segments: segments,
                bounds: dayBounds,
                focusSession: nil,
                shortRestSession: nil,
                longBreakSession: nil,
                liveProjection: live
            ) {
                blocks.append(block)
            }
        }

        return blocks.sorted { $0.start < $1.start }
    }

    // MARK: - Private Segment Helpers

    static func carveSegments(
        idPrefix: String,
        start: Date,
        end: Date,
        baseKind: PlannerSegmentKind,
        pauses: [PauseInterval],
        now: Date,
        allowProjection: Bool
    ) -> [PlannerBlockSegment] {
        guard end > start else { return [] }

        let clippedPauses = pauses
            .compactMap { pause -> PauseInterval? in
                let pStart = max(start, pause.startedAt)
                let pEnd = min(end, pause.endedAt)
                guard pEnd > pStart else { return nil }
                return PauseInterval(startedAt: pStart, endedAt: pEnd)
            }
            .sorted { $0.startedAt < $1.startedAt }

        // Merge overlapping/touching pause intervals if any exist.
        var mergedPauses: [PauseInterval] = []
        for pause in clippedPauses {
            if let last = mergedPauses.last, pause.startedAt <= last.endedAt {
                mergedPauses[mergedPauses.count - 1] = PauseInterval(
                    startedAt: last.startedAt,
                    endedAt: max(last.endedAt, pause.endedAt)
                )
            } else {
                mergedPauses.append(pause)
            }
        }

        var result: [PlannerBlockSegment] = []
        var cursor = start
        var index = 0

        func appendBaseSpan(from spanStart: Date, to spanEnd: Date) {
            guard spanEnd > spanStart else { return }
            if allowProjection && spanStart < now && spanEnd > now {
                result.append(
                    PlannerBlockSegment(
                        id: "\(idPrefix)-seg-\(index)",
                        kind: baseKind,
                        start: spanStart,
                        end: now,
                        isProjected: false
                    )
                )
                index += 1
                result.append(
                    PlannerBlockSegment(
                        id: "\(idPrefix)-seg-\(index)",
                        kind: baseKind,
                        start: now,
                        end: spanEnd,
                        isProjected: true
                    )
                )
                index += 1
            } else {
                let isProjected = allowProjection && spanStart >= now
                result.append(
                    PlannerBlockSegment(
                        id: "\(idPrefix)-seg-\(index)",
                        kind: baseKind,
                        start: spanStart,
                        end: spanEnd,
                        isProjected: isProjected
                    )
                )
                index += 1
            }
        }

        for pause in mergedPauses {
            if pause.startedAt > cursor {
                appendBaseSpan(from: cursor, to: pause.startedAt)
            }
            result.append(
                PlannerBlockSegment(
                    id: "\(idPrefix)-pause-\(index)",
                    kind: .pause,
                    start: pause.startedAt,
                    end: pause.endedAt,
                    isProjected: false
                )
            )
            index += 1
            cursor = max(cursor, pause.endedAt)
        }

        if end > cursor {
            appendBaseSpan(from: cursor, to: end)
        }

        return result
    }

    private static func makeClampedBlock(
        id: String,
        taskName: String,
        isLongBreak: Bool,
        isLive: Bool,
        isPaused: Bool,
        segments: [PlannerBlockSegment],
        bounds: TimeRange,
        focusSession: FocusSessionRecord?,
        shortRestSession: FocusSessionRecord?,
        longBreakSession: FocusSessionRecord?,
        liveProjection: LiveTimerProjection?
    ) -> PlannerPomodoroBlock? {
        let clampedSegments = segments.compactMap { seg -> PlannerBlockSegment? in
            let s = max(seg.start, bounds.start)
            let e = min(seg.end, bounds.end)
            guard e > s else { return nil }
            return PlannerBlockSegment(
                id: seg.id,
                kind: seg.kind,
                start: s,
                end: e,
                isProjected: seg.isProjected
            )
        }

        guard let first = clampedSegments.first, let last = clampedSegments.last else {
            return nil
        }

        return PlannerPomodoroBlock(
            id: id,
            taskName: taskName,
            isLongBreak: isLongBreak,
            isLive: isLive,
            isPaused: isPaused,
            start: first.start,
            end: last.end,
            segments: clampedSegments,
            focusSession: focusSession,
            shortRestSession: shortRestSession,
            longBreakSession: longBreakSession,
            liveProjection: liveProjection
        )
    }
}
