import SwiftUI

/// What the editor opens on: a new task (optionally in a quadrant, from the matrix) or an
/// existing one by id, so schedule changes made inside the sheet show at once.
enum TasksEditorTarget: Identifiable, Hashable {
    case new(TaskQuadrant?)
    case edit(String)

    var id: String {
        switch self {
        case .new(let quadrant): "new-\(quadrant?.rawValue ?? "none")"
        case .edit(let id): id
        }
    }
}

/// Create or edit a task: title, notes, due date, urgent and important, area, estimate, status
/// and tags. An existing task also gets its schedule (suggest a slot, unschedule) and Delete.
struct TasksEditorSheet: View {
    let store: TasksStore
    let target: TasksEditorTarget
    /// Tells the list what happened once the sheet is gone (saved, created, deleted).
    let onFinish: (ToastMessage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AreasStore.self) private var areas

    @State private var title = ""
    @State private var notes = ""
    @State private var hasDue = false
    @State private var dueDate = Day.today().date
    @State private var urgent = false
    @State private var important = false
    @State private var areaID: String?
    @State private var minutesText = ""
    @State private var status: TaskItemStatus = .todo
    @State private var tagsText = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var confirmDelete = false
    @State private var toast: ToastMessage?
    @State private var filled = false
    @FocusState private var titleFocused: Bool

    private var taskID: String? {
        if case .edit(let id) = target { return id }
        return nil
    }

    private var task: TaskItem? { taskID.flatMap { store.task(id: $0) } }
    private var isNew: Bool { taskID == nil }
    private var today: Day { Day.today() }
    private var quadrant: TaskQuadrant { TaskQuadrant(urgent: urgent, important: important) }
    private var minutes: Int? { Int(minutesText.trimmingCharacters(in: .whitespaces)) }
    private var minutesInvalid: Bool {
        let text = minutesText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return false }
        guard let value = Int(text) else { return true }
        return !(1...1440).contains(value)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !minutesInvalid && !busy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                        .font(.body.weight(.medium))
                        .focused($titleFocused)
                        .submitLabel(.done)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...8)
                }

                Section {
                    Toggle(isOn: $hasDue.animation()) {
                        Label("Due date", systemImage: "calendar")
                    }
                    if hasDue {
                        DatePicker("Date", selection: $dueDate, displayedComponents: .date)
                    }
                }

                Section {
                    Toggle(isOn: $urgent) {
                        Label("Urgent", systemImage: "exclamationmark.circle")
                    }
                    Toggle(isOn: $important) {
                        Label("Important", systemImage: "star")
                    }
                } footer: {
                    Text("\(quadrant.title): \(quadrant.hint.lowercased()).")
                }

                Section {
                    Picker(selection: $areaID) {
                        Text("None").tag(String?.none)
                        ForEach(areas.areas) { area in
                            Text(area.name).tag(Optional(area.id))
                        }
                    } label: {
                        Label("Area", systemImage: "square.grid.2x2")
                    }
                    LabeledContent {
                        HStack(spacing: 4) {
                            TextField("None", text: $minutesText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                            if !minutesText.isEmpty { Text("min").foregroundStyle(.secondary) }
                        }
                    } label: {
                        Label("Estimate", systemImage: "hourglass")
                    }
                    Picker(selection: $status) {
                        ForEach(TaskItemStatus.allCases) { status in
                            Text(status.title).tag(status)
                        }
                    } label: {
                        Label("Status", systemImage: "tray")
                    }
                    LabeledContent {
                        TextField("None", text: $tagsText)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } label: {
                        Label("Tags", systemImage: "number")
                    }
                } footer: {
                    if minutesInvalid {
                        Text("The estimate is in whole minutes, 1 to 1440.").foregroundStyle(.red)
                    } else {
                        Text("Tags are comma separated. Completing a task logs its estimate in Hours.")
                    }
                }

                if let task {
                    scheduleSection(task)
                    infoSection(task)
                    Section {
                        Button("Delete task", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }

                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .environment(\.timeZone, Calendar.pozzy.timeZone)
            .environment(\.calendar, Calendar.pozzy)
            .navigationTitle(isNew ? "New task" : "Edit task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Add" : "Save", role: .confirm) { save() }
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete task", role: .destructive) { delete() }
            } message: {
                Text(task?.title ?? "")
            }
            .toast($toast)
        }
        .onAppear(perform: fill)
        .onChange(of: task?.status) { _, new in
            // Scheduling inside the sheet changes the status on the server; keep the form in step
            // so Save does not put the old status back.
            if let new { status = new }
        }
        .interactiveDismissDisabled(busy)
    }

    // MARK: - Sections

    @ViewBuilder
    private func scheduleSection(_ task: TaskItem) -> some View {
        Section {
            if let start = task.scheduledStart {
                LabeledContent {
                    Text(TasksFormat.scheduled(start, task.scheduledEnd, today: today))
                } label: {
                    Label("Scheduled", systemImage: "calendar.badge.clock")
                }
                Button("Unschedule", role: .destructive) { unschedule(task) }
            }
            if !task.isClosed {
                NavigationLink {
                    TasksSlotsView(store: store, taskID: task.id) { message in
                        toast = ToastMessage(text: message)
                    }
                } label: {
                    Label(task.isScheduled ? "Find another slot" : "Suggest a slot", systemImage: "calendar.badge.plus")
                }
            }
        } header: {
            Text("Schedule")
        } footer: {
            if !task.isClosed {
                Text("Free slots come from your calendar and working hours. Accepting one blocks the time in your calendar.")
            }
        }
    }

    @ViewBuilder
    private func infoSection(_ task: TaskItem) -> some View {
        if task.source != "manual" || task.completedAt != nil || task.createdAt != nil {
            Section {
                if task.source != "manual" {
                    LabeledContent("Source", value: sourceLabel(task.source))
                }
                if let created = task.createdAt {
                    LabeledContent("Created", value: TasksFormat.shortDay(Day(created)))
                }
                if let completed = task.completedAt, task.isDone {
                    LabeledContent("Completed", value: "\(TasksFormat.shortDay(Day(completed))), \(APIDate.time(completed))")
                }
            }
        }
    }

    private func sourceLabel(_ source: String) -> String {
        switch source {
        case "capture": "Capture"
        case "email": "Mail"
        case "three_do": "Three do's"
        default: source.capitalized
        }
    }

    // MARK: - Actions

    private func fill() {
        guard !filled else { return }
        filled = true
        switch target {
        case .new(let quadrant):
            if let quadrant {
                urgent = quadrant.urgent
                important = quadrant.important
            }
            titleFocused = true
        case .edit:
            guard let task else { return }
            title = task.title
            notes = task.description ?? ""
            hasDue = task.dueDate != nil
            dueDate = (task.dueDate ?? today).date
            urgent = task.urgent
            important = task.important
            areaID = task.areaId
            minutesText = task.estimatedMinutes.map(String.init) ?? ""
            status = task.status
            tagsText = task.tags.joined(separator: ", ")
        }
    }

    private var formBody: TasksBody {
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        return TasksBody(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            description: trimmedNotes.isEmpty ? nil : trimmedNotes,
            areaId: areaID,
            tags: TasksFormat.tags(from: tagsText),
            urgent: urgent,
            important: important,
            status: status,
            dueDate: hasDue ? Day(dueDate) : nil,
            estimatedMinutes: minutes
        )
    }

    private func save() {
        guard canSave else { return }
        busy = true
        errorText = nil
        let body = formBody
        Task {
            defer { busy = false }
            do {
                if let taskID {
                    let saved = try await store.update(taskID, body)
                    onFinish(ToastMessage(text: "Saved “\(saved.title)”"))
                } else {
                    let created = try await store.create(body)
                    onFinish(ToastMessage(text: "Added “\(created.title)”"))
                }
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func delete() {
        guard let task else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.delete(task)
                onFinish(ToastMessage(text: "Deleted “\(task.title)”"))
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func unschedule(_ task: TaskItem) {
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await store.unschedule(task.id)
                toast = ToastMessage(text: "Unscheduled")
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}
