import Foundation

enum TimerPhase: String, Codable, CaseIterable, Sendable {
    case focus
    case shortRest
    case longRest

    var displayTitle: String {
        switch self {
        case .focus:
            return "Focus"
        case .shortRest:
            return "Rest"
        case .longRest:
            return "Long Break"
        }
    }

    var isFocus: Bool {
        self == .focus
    }

    var isRest: Bool {
        self == .shortRest || self == .longRest
    }

    var systemImageName: String {
        switch self {
        case .focus:
            return "flame.fill"
        case .shortRest:
            return "cup.and.saucer.fill"
        case .longRest:
            return "leaf.fill"
        }
    }
}
