import SwiftData
import SwiftUI

@main
struct GrinderApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        Window("Grinder", id: SceneID.main) {
            MainTimerView(coordinator: coordinator)
        }
        .defaultSize(width: 300, height: 365)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)

        WindowGroup("Task", id: SceneID.taskEditor, for: TaskEditorRequest.self) { $request in
            if let request {
                TaskEditorWindowView(coordinator: coordinator, request: request)
            }
        }
        .defaultSize(width: 350, height: 240)
        .windowResizability(.contentSize)

        WindowGroup("Focus Report", id: SceneID.dayReport, for: Date.self) { $date in
            if let date {
                DayReportWindowView(coordinator: coordinator, date: date)
            }
        }
        .defaultSize(width: 500, height: 460)

        Window("Past Reports", id: SceneID.pastReports) {
            PastReportsCalendarView(coordinator: coordinator)
        }
        .defaultSize(width: 360, height: 380)
        .windowResizability(.contentMinSize)

        Settings {
            PreferencesView(coordinator: coordinator)
        }
    }
}
