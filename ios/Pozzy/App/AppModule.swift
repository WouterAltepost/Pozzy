import SwiftUI

/// Every module behind the More tab, in the order and colours of the web app's More page.
/// A module's screen is `<Name>RootView` in `Features/<Name>/`: it sets its own navigation
/// title and is pushed onto the More tab's navigation stack (it has no NavigationStack itself).
enum AppModule: String, CaseIterable, Identifiable, Hashable {
    case agenda, tasks, goals, review, training, mail, hours, capture, study, notes, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .agenda: "Agenda"
        case .tasks: "Tasks"
        case .goals: "Goals"
        case .review: "Weekly review"
        case .training: "Locked In"
        case .mail: "Mail"
        case .hours: "Hours"
        case .capture: "Capture"
        case .study: "Study"
        case .notes: "Notes"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .agenda: "calendar"
        case .tasks: "checklist"
        case .goals: "target"
        case .review: "list.clipboard"
        case .training: "figure.run"
        case .mail: "envelope.fill"
        case .hours: "timer"
        case .capture: "bolt.fill"
        case .study: "graduationcap.fill"
        case .notes: "note.text"
        case .settings: "gearshape.fill"
        }
    }

    var color: Color {
        switch self {
        case .agenda: Color(red: 1.0, green: 0.23, blue: 0.19)
        case .tasks: Color(red: 0.0, green: 0.48, blue: 1.0)
        case .goals: Color(red: 1.0, green: 0.58, blue: 0.0)
        case .review: Color(red: 0.69, green: 0.32, blue: 0.87)
        case .training: Color(red: 1.0, green: 0.22, blue: 0.37)
        case .mail: Color(red: 0.20, green: 0.67, blue: 0.86)
        case .hours: Color(red: 0.35, green: 0.34, blue: 0.84)
        case .capture: Color(red: 1.0, green: 0.75, blue: 0.0)
        case .study: Color(red: 0.20, green: 0.78, blue: 0.35)
        case .notes: Color(red: 0.97, green: 0.71, blue: 0.0)
        case .settings: Color(red: 0.56, green: 0.56, blue: 0.58)
        }
    }

    @ViewBuilder
    var screen: some View {
        switch self {
        case .agenda: AgendaRootView()
        case .tasks: TasksRootView()
        case .goals: GoalsRootView()
        case .review: ReviewRootView()
        case .training: TrainingRootView()
        case .mail: MailRootView()
        case .hours: HoursRootView()
        case .capture: CaptureRootView()
        case .study: StudyRootView()
        case .notes: NotesRootView()
        case .settings: SettingsRootView()
        }
    }
}
