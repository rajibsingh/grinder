import Foundation

/// Represents a mid-session pause interval recorded during an active tracking period.
struct PauseInterval: Codable, Equatable, Hashable, Sendable {
    let startedAt: Date
    let endedAt: Date

    init(startedAt: Date, endedAt: Date) {
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
    }

    var durationSeconds: Int {
        max(0, Int(endedAt.timeIntervalSince(startedAt).rounded()))
    }
}

extension Array where Element == PauseInterval {
    /// Clips pause intervals to `[start, end)` and discards any empty results.
    func clipped(from start: Date, to end: Date) -> [PauseInterval] {
        compactMap { pause in
            let s = Swift.max(start, pause.startedAt)
            let e = Swift.min(end, pause.endedAt)
            guard e > s else { return nil }
            return PauseInterval(startedAt: s, endedAt: e)
        }
        .sorted { $0.startedAt < $1.startedAt }
    }

    /// Clips pause intervals to `[start, end)` and merges any overlapping or touching intervals.
    func clippedAndMerged(from start: Date, to end: Date) -> [PauseInterval] {
        let sorted = clipped(from: start, to: end)
        var merged: [PauseInterval] = []
        merged.reserveCapacity(sorted.count)
        for pause in sorted {
            if let last = merged.last, pause.startedAt <= last.endedAt {
                merged[merged.count - 1] = PauseInterval(
                    startedAt: last.startedAt,
                    endedAt: Swift.max(last.endedAt, pause.endedAt)
                )
            } else {
                merged.append(pause)
            }
        }
        return merged
    }
}
