import SwiftData
import SwiftUI

@main
struct GrinderApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        Window("Grinder", id: SceneID.main) {
            MainTimerView(coordinator: coordinator)
        }
        .defaultSize(width: 304, height: 388)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)

        Window("Planner", id: SceneID.planner) {
            PlannerWindowView(coordinator: coordinator)
        }
        .defaultSize(width: 500, height: 700)
        .windowResizability(.contentMinSize)

        WindowGroup("Task", id: SceneID.taskEditor, for: TaskEditorRequest.self) { $request in
            if let request {
                TaskEditorWindowView(coordinator: coordinator, request: request)
            }
        }
        .defaultSize(width: 360, height: 245)
        .windowResizability(.contentSize)

        WindowGroup("Daily Report", id: SceneID.dayReport, for: Date.self) { $date in
            if let date {
                DayReportWindowView(coordinator: coordinator, date: date)
            }
        }
        .defaultSize(width: 520, height: 480)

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
