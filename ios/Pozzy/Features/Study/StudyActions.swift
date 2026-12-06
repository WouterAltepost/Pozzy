import SwiftUI

/// Where a Study row leads. Registered once on the Study screen, so details can push each other.
nonisolated enum StudyRoute: Hashable, Sendable {
    case deadline(String)
    case course(String)
    case application(String)
}

/// The forms the Study screens open as sheets.
enum StudySheet: Identifiable {
    case newDeadline(courseID: String?)
    case editDeadline(StudyDeadline)
    case newCourse
    case editCourse(StudyCourse)
    case newApplication
    case editApplication(StudyApplication)

    var id: String {
        switch self {
        case .newDeadline(let courseID): "new-deadline-\(courseID ?? "")"
        case .editDeadline(let d): "deadline-\(d.id)"
        case .newCourse: "new-course"
        case .editCourse(let c): "course-\(c.id)"
        case .newApplication: "new-application"
        case .editApplication(let a): "application-\(a.id)"
        }
    }

    @ViewBuilder
    func form(store: StudyStore, onSaved: @escaping (String) -> Void) -> some View {
        switch self {
        case .newDeadline(let courseID):
            StudyDeadlineForm(store: store, initial: nil, presetCourseID: courseID, onSaved: onSaved)
        case .editDeadline(let deadline):
            StudyDeadlineForm(store: store, initial: deadline, presetCourseID: nil, onSaved: onSaved)
        case .newCourse:
            StudyCourseForm(store: store, initial: nil, onSaved: onSaved)
        case .editCourse(let course):
            StudyCourseForm(store: store, initial: course, onSaved: onSaved)
        case .newApplication:
            StudyApplicationForm(store: store, initial: nil, onSaved: onSaved)
        case .editApplication(let row):
            StudyApplicationForm(store: store, initial: row, onSaved: onSaved)
        }
    }
}

/// What a confirmation dialog is about to delete.
enum StudyDeletion: Identifiable {
    case deadline(StudyDeadline)
    case course(StudyCourse)
    case application(StudyApplication)

    var id: String {
        switch self {
        case .deadline(let d): "d-\(d.id)"
        case .course(let c): "c-\(c.id)"
        case .application(let a): "a-\(a.id)"
        }
    }

    var title: String {
        switch self {
        case .deadline(let d): "Delete \u{201C}\(d.title)\u{201D}?"
        case .course(let c): "Delete course \u{201C}\(c.name)\u{201D}?"
        case .application(let a): "Delete application at \(a.company)?"
        }
    }

    var message: String {
        switch self {
        case .deadline: "Its task in Tasks is deleted too, unless it is done."
        case .course: "Its deadlines are deleted too."
        case .application: "This cannot be undone."
        }
    }

    var buttonLabel: String {
        switch self {
        case .deadline: "Delete deadline"
        case .course: "Delete course"
        case .application: "Delete application"
        }
    }
}

/// The writes several Study screens share. Each reports in the toast, with Undo where the
/// change is easy to take back.
enum StudyActions {
    static func run(_ toast: Binding<ToastMessage?>, _ work: @escaping () async throws -> ToastMessage?) {
        Task {
            do {
                if let message = try await work() { toast.wrappedValue = message }
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast.wrappedValue = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    static func toggleDone(_ deadline: StudyDeadline, store: StudyStore, toast: Binding<ToastMessage?>) {
        run(toast) {
            let updated = try await store.setDeadlineDone(id: deadline.id, !deadline.done)
            return ToastMessage(text: "\(updated.title) \(updated.done ? "done" : "not done")", undo: {
                run(toast) {
                    try await store.setDeadlineDone(id: deadline.id, deadline.done)
                    return nil
                }
            })
        }
    }

    static func move(_ row: StudyApplication, to status: StudyApplicationStatus, store: StudyStore, toast: Binding<ToastMessage?>) {
        guard status != row.status else { return }
        run(toast) {
            let updated = try await store.setApplicationStatus(id: row.id, status)
            return ToastMessage(text: "\(updated.company) moved to \(status.label)", undo: {
                run(toast) {
                    try await store.setApplicationStatus(id: row.id, row.status)
                    return nil
                }
            })
        }
    }

    static func setStatus(_ course: StudyCourse, to status: StudyCourseStatus, store: StudyStore, toast: Binding<ToastMessage?>) {
        guard status != course.status else { return }
        run(toast) {
            try await store.setCourseStatus(id: course.id, status)
            return ToastMessage(text: "\(course.name) is \(status.rawValue)", undo: {
                run(toast) {
                    try await store.setCourseStatus(id: course.id, course.status)
                    return nil
                }
            })
        }
    }

    /// Deletes and reports. `then` runs after a successful delete (a detail pops itself); the
    /// toast is set first, while the view that asked is still on screen.
    static func delete(_ deletion: StudyDeletion, store: StudyStore, toast: Binding<ToastMessage?>, then: @escaping () -> Void = {}) {
        run(toast) {
            let message: String
            switch deletion {
            case .deadline(let d):
                try await store.deleteDeadline(id: d.id)
                message = "Deleted \(d.title)"
            case .course(let c):
                try await store.deleteCourse(id: c.id)
                message = "Deleted \(c.name)"
            case .application(let a):
                try await store.deleteApplication(id: a.id)
                message = "Deleted application at \(a.company)"
            }
            toast.wrappedValue = ToastMessage(text: message)
            then()
            return nil
        }
    }
}

nonisolated extension StudyApplicationStatus {
    /// The next column on the web app's board, for the quick swipe.
    var studyNext: StudyApplicationStatus? {
        switch self {
        case .found: .applied
        case .applied: .interview
        case .interview: .offer
        case .offer, .rejected: nil
        }
    }
}
