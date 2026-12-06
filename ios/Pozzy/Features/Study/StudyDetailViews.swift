import SwiftUI

/// One deadline: when it is due, done, and the task the API made for it.
struct StudyDeadlineDetailView: View {
    let store: StudyStore
    let id: String
    /// The Study screen's toast: a delete that pops this screen reports there. This screen's own
    /// messages use its own toast, because the shared overlay clears its toast when its view
    /// goes away.
    @Binding var rootToast: ToastMessage?

    @Environment(\.dismiss) private var dismiss
    @State private var toast: ToastMessage?
    @State private var sheet: StudySheet?
    @State private var deletion: StudyDeletion?
    @State private var task: LinkedTaskState = .loading
    @State private var tap = 0

    enum LinkedTaskState {
        case none, loading, loaded(StudyLinkedTask), missing, failed(String)
    }

    var body: some View {
        Group {
            if let deadline = store.deadline(id: id) {
                content(deadline)
            } else {
                ContentUnavailableView("Deadline deleted", systemImage: "calendar.badge.minus")
            }
        }
        .navigationTitle("Deadline")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { sheet in
            sheet.form(store: store) { toast = ToastMessage(text: $0) }
        }
        .confirmationDialog(deletion?.title ?? "", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible, presenting: deletion) { item in
            Button(item.buttonLabel, role: .destructive) {
                StudyActions.delete(item, store: store, toast: $rootToast) { dismiss() }
            }
        } message: { item in
            Text(item.message)
        }
        .toast($toast)
        .sensoryFeedback(.impact(weight: .light), trigger: tap)
    }

    private func content(_ deadline: StudyDeadline) -> some View {
        let today = store.today
        let urgency = StudyFormat.urgency(deadline.dueDay, today: today, done: deadline.done)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(deadline.title)
                        .font(.title3.weight(.semibold))
                    Text("\(Image(systemName: deadline.type.symbol)) \(deadline.type.label)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                if store.course(id: deadline.courseId) != nil {
                    NavigationLink(value: StudyRoute.course(deadline.courseId)) {
                        LabeledContent("Course", value: deadline.courseName ?? deadline.courseLabel)
                    }
                } else {
                    LabeledContent("Course", value: deadline.courseName ?? deadline.courseLabel)
                }

                LabeledContent("Due") {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(StudyFormat.dayTime(deadline.dueAt, today: today))
                            .foregroundStyle(.primary)
                        Text(StudyFormat.relative(deadline.dueDay, today: today))
                            .font(.footnote)
                            .foregroundStyle(urgency == .later || urgency == .done ? Color.secondary : urgency.color)
                    }
                    .monospacedDigit()
                }

                Toggle("Done", isOn: Binding(
                    get: { deadline.done },
                    set: { _ in
                        tap += 1
                        StudyActions.toggleDone(deadline, store: store, toast: $toast)
                    }
                ))
            }

            Section {
                linkedTask
            } header: {
                Text("Linked task")
            } footer: {
                Text("Pozzy made this task when the deadline was added. It follows the deadline's title and due day and is completed with it.")
            }

            Section {
                Button("Delete deadline", role: .destructive) { deletion = .deadline(deadline) }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { sheet = .editDeadline(deadline) }
            }
        }
        .task(id: deadline) { await loadTask(deadline.taskId) }
    }

    @ViewBuilder
    private var linkedTask: some View {
        switch task {
        case .none:
            Text("No linked task")
                .foregroundStyle(.secondary)
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
        case .missing:
            Text("The linked task was deleted in Tasks.")
                .foregroundStyle(.secondary)
        case .failed(let message):
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .loaded(let linked):
            VStack(alignment: .leading, spacing: 2) {
                Text(linked.title)
                Text(taskMeta(linked))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
            NavigationLink {
                TasksRootView()
            } label: {
                Label("Open Tasks", systemImage: "checklist")
            }
        }
    }

    private func taskMeta(_ linked: StudyLinkedTask) -> String {
        var parts = [StudyFormat.taskStatus(linked.status)]
        if let due = linked.dueDate { parts.append("due \(StudyFormat.day(due, today: store.today))") }
        if linked.urgent { parts.append("urgent") }
        if linked.important { parts.append("important") }
        return parts.joined(separator: " · ")
    }

    private func loadTask(_ taskID: String?) async {
        guard let taskID else {
            task = .none
            return
        }
        if case .loaded(let current) = task, current.id != taskID { task = .loading }
        do {
            task = .loaded(try await store.linkedTask(id: taskID))
        } catch is CancellationError {
        } catch APIError.server(code: "not_found", _, _) {
            task = .missing
        } catch APIError.http(404) {
            task = .missing
        } catch {
            task = .failed(error.localizedDescription)
        }
    }
}

/// One course: its details, status and every deadline it has, done ones included.
struct StudyCourseDetailView: View {
    let store: StudyStore
    let id: String
    /// The Study screen's toast: a delete that pops this screen reports there. This screen's own
    /// messages use its own toast, because the shared overlay clears its toast when its view
    /// goes away.
    @Binding var rootToast: ToastMessage?

    @Environment(\.dismiss) private var dismiss
    @State private var toast: ToastMessage?
    @State private var sheet: StudySheet?
    @State private var deletion: StudyDeletion?
    @State private var tap = 0

    var body: some View {
        Group {
            if let course = store.course(id: id) {
                content(course)
            } else {
                ContentUnavailableView("Course deleted", systemImage: "graduationcap")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { sheet in
            sheet.form(store: store) { toast = ToastMessage(text: $0) }
        }
        .confirmationDialog(deletion?.title ?? "", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible, presenting: deletion) { item in
            Button(item.buttonLabel, role: .destructive) {
                if case .course = item {
                    StudyActions.delete(item, store: store, toast: $rootToast) { dismiss() }
                } else {
                    // Deleting one of its deadlines keeps the course open.
                    StudyActions.delete(item, store: store, toast: $toast)
                }
            }
        } message: { item in
            Text(item.message)
        }
        .toast($toast)
        .sensoryFeedback(.impact(weight: .light), trigger: tap)
    }

    private func content(_ course: StudyCourse) -> some View {
        let deadlines = course.deadlines ?? []
        return List {
            Section {
                LabeledContent("Code", value: course.code ?? "None")
                LabeledContent("Period", value: course.period ?? "None")
                LabeledContent("ECTS", value: course.ects.map(StudyFormat.number) ?? "None")
                Picker("Status", selection: Binding(
                    get: { course.status },
                    set: { status in
                        tap += 1
                        StudyActions.setStatus(course, to: status, store: store, toast: $toast)
                    }
                )) {
                    ForEach(StudyCourseStatus.allCases) { status in
                        Text(status.label).tag(status)
                    }
                }
                .pickerStyle(.menu)
            }

            Section {
                ForEach(deadlines) { deadline in
                    StudyDeadlineRow(deadline: deadline, today: store.today, showsCourse: false) {
                        tap += 1
                        StudyActions.toggleDone(deadline, store: store, toast: $toast)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { deletion = .deadline(deadline) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button { sheet = .editDeadline(deadline) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.gray)
                    }
                }
                Button {
                    sheet = .newDeadline(courseID: course.id)
                } label: {
                    Label("Add deadline", systemImage: "plus")
                }
            } header: {
                Text("Deadlines")
            }

            Section {
                Button("Delete course", role: .destructive) { deletion = .course(course) }
            } footer: {
                Text("Deleting the course deletes its deadlines and their open tasks.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(course.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { sheet = .editCourse(course) }
            }
        }
    }
}

/// One internship application: status, dates, next step, notes and the link.
struct StudyApplicationDetailView: View {
    let store: StudyStore
    let id: String
    /// The Study screen's toast: a delete that pops this screen reports there. This screen's own
    /// messages use its own toast, because the shared overlay clears its toast when its view
    /// goes away.
    @Binding var rootToast: ToastMessage?

    @Environment(\.dismiss) private var dismiss
    @State private var toast: ToastMessage?
    @State private var sheet: StudySheet?
    @State private var deletion: StudyDeletion?
    @State private var tap = 0

    var body: some View {
        Group {
            if let row = store.application(id: id) {
                content(row)
            } else {
                ContentUnavailableView("Application deleted", systemImage: "briefcase")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { sheet in
            sheet.form(store: store) { toast = ToastMessage(text: $0) }
        }
        .confirmationDialog(deletion?.title ?? "", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible, presenting: deletion) { item in
            Button(item.buttonLabel, role: .destructive) {
                StudyActions.delete(item, store: store, toast: $rootToast) { dismiss() }
            }
        } message: { item in
            Text(item.message)
        }
        .toast($toast)
        .sensoryFeedback(.impact(weight: .light), trigger: tap)
    }

    private func content(_ row: StudyApplication) -> some View {
        let today = store.today
        return List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.company)
                        .font(.title3.weight(.semibold))
                    if let role = row.role, !role.isEmpty {
                        Text(role)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                Picker("Status", selection: Binding(
                    get: { row.status },
                    set: { status in
                        tap += 1
                        StudyActions.move(row, to: status, store: store, toast: $toast)
                    }
                )) {
                    ForEach(StudyApplicationStatus.allCases) { status in
                        Text(status.label).tag(status)
                    }
                }
                .pickerStyle(.menu)

                LabeledContent("Applied on", value: row.appliedAt.map { StudyFormat.day($0, today: today) } ?? "Not yet")
            }

            Section("Next step") {
                if row.nextStep?.isEmpty == false || row.nextStepDate != nil {
                    if let step = row.nextStep, !step.isEmpty {
                        Text(step)
                    }
                    if let date = row.nextStepDate {
                        LabeledContent("Date") {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(StudyFormat.day(date, today: today))
                                    .foregroundStyle(.primary)
                                Text(StudyFormat.relative(date, today: today))
                                    .font(.footnote)
                                    .foregroundStyle(StudyFormat.stepIsSoon(date, today: today) ? Color.orange : Color.secondary)
                            }
                        }
                    }
                } else {
                    Text("None planned")
                        .foregroundStyle(.secondary)
                }
            }

            if let notes = row.notes, !notes.isEmpty {
                Section("Notes") {
                    Text(notes)
                }
            }

            if let link = row.link, !link.isEmpty {
                Section {
                    if let url = URL(string: link), url.scheme != nil {
                        Link(destination: url) {
                            Label("Open link", systemImage: "safari")
                        }
                    }
                } footer: {
                    Text(link)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Section {
                Button("Delete application", role: .destructive) { deletion = .application(row) }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(row.company)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { sheet = .editApplication(row) }
            }
        }
    }
}
