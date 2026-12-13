import Foundation
import UserNotifications

@MainActor
protocol NotificationSending {
    func requestAuthorizationIfNeeded() async -> Bool
    func sendPeriodCompletedNotification(completedPhase: TimerPhase, nextPhase: TimerPhase, taskName: String?)
}

@MainActor
final class NotificationService: NSObject, NotificationSending {
    private let center: UNUserNotificationCenter

    override init() {
        self.center = UNUserNotificationCenter.current()
        super.init()
        self.center.delegate = self
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .badge])) ?? false
        case .denied, .ephemeral:
            return false
        @unknown default:
            return false
        }
    }

    func sendPeriodCompletedNotification(
        completedPhase: TimerPhase,
        nextPhase: TimerPhase,
        taskName: String?
    ) {
        let content = UNMutableNotificationContent()
        switch completedPhase {
        case .focus:
            content.title = "Focus Complete"
            let label = taskName.map { "\($0) finished." } ?? "Focus session finished."
            content.body = "\(label) Time for \(nextPhase.displayTitle.lowercased())."
        case .shortRest:
            content.title = "Rest Complete"
            content.body = "Ready to get back to focus."
        case .longRest:
            content.title = "Long Break Complete"
            content.body = "Recharged and ready for a fresh focus cycle."
        }

        // Sound is handled explicitly by SoundService so system sound selection works consistently.
        let request = UNNotificationRequest(
            identifier: "grinder.period.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
