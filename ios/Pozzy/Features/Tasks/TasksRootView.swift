import SwiftUI

/// Tasks: one list grouped by due date (as on the web app), or the Eisenhower matrix as four
/// sections. The circle or a swipe completes a task with Undo; the row opens the editor; the
/// context menu moves it to another quadrant, finds a slot or deletes it.
struct TasksRootView: View {
    var body: some View {
        StoreHost(TasksStore.init) { store in
            TasksScreen(store: store)
        }
        .navigationTitle("Tasks")
    }
}

enum TasksLayout: String, CaseIterable, Identifiable {
    case list, matrix

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct TasksScreen: View {
    @Bindable var store: TasksStore

    @Environment(AreasStore.self) private var areas
    @AppStorage("tasks.layout") private var layout: TasksLayout = .list
    @State private var editing: TasksEditorTarget?
    @State private var slotsTaskID: String?
    @State private var deleting: TaskItem?
    @State private var logging: TaskItem?
    @State private var logMinutes = ""
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0
    @State private var successTrigger = 0

    private var today: Day { Day.today() }

    var body: some View {
        content
            .navigationTitle("Tasks")
            .navigationSubtitle(store.hasLoaded ? "\(store.openCount) open" : "")
            .searchable(text: $store.query, prompt: "Search tasks")
            .toolbar { toolbar }
            .task(id: store.query) {
                // Typing in search waits a moment before asking the server.
                if store.hasLoaded {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                }
                await store.load()
            }
            .onChange(of: store.areaFilter) { reload() }
            .onChange(of: store.includeClosed) { reload() }
            .onReceive(NotificationCenter.default.publisher(for: .captureCreatedRecord)) { _ in reload() }
            .sheet(item: $editing) { target in
                TasksEditorSheet(store: store, target: target) { message in
                    toast = message
                }
            }
            .sheet(item: Binding(get: { slotsTaskID.map(TasksSlotsTarget.init) }, set: { slotsTaskID = $0?.id })) { target in
                NavigationStack {
                    TasksSlotsView(store: store, taskID: target.id, showsClose: true) { message in
                        toast = ToastMessage(text: message)
                    }
                }
            }
            .confirmationDialog("Delete this task?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { task in
                Button("Delete task", role: .destructive) { delete(task) }
            } message: { task in
                Text(task.title)
            }
            .alert("Log time", isPresented: Binding(get: { logging != nil }, set: { if !$0 { logging = nil } }), presenting: logging) { task in
                TextField("Minutes", text: $logMinutes)
                    .keyboardType(.numberPad)
                Button("Complete") { complete(task, minutes: Int(logMinutes.trimmingCharacters(in: .whitespaces))) }
                Button("Cancel", role: .cancel) {}
            } message: { task in
                Text("Minutes spent on “\(task.title)”. Leave empty to log the estimate.")
            }
            .toast($toast)
            .sensoryFeedback(.success, trigger: successTrigger)
            .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load tasks", message: error) { await store.load() }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var list: some View {
        List {
            Section {
                Picker("Layout", selection: $layout) {
                    ForEach(TasksLayout.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
            }
            .listSectionSpacing(.compact)

            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }

            switch layout {
            case .list: dueSections
            case .matrix: matrixSections
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    @ViewBuilder
    private var dueSections: some View {
        let sections = TasksFormat.sections(store.visible, today: today, lingering: store.lingering)
        if sections.isEmpty {
            Section { emptyState }
        }
        ForEach(sections, id: \.section) { group in
            Section {
                ForEach(group.tasks) { task in row(task) }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text(group.section.title)
                        .foregroundStyle(headerColor(group.section))
                    Spacer()
                    Text("\(group.tasks.count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .headerProminence(.increased)
        }
    }

    @ViewBuilder
    private var matrixSections: some View {
        let matrix = TasksFormat.quadrants(store.visible, lingering: store.lingering)
        ForEach(matrix.quadrants, id: \.quadrant) { group in
            Section {
                if group.tasks.isEmpty {
                    Button {
                        editing = .new(group.quadrant)
                    } label: {
                        Label("Add a task here", systemImage: "plus.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Add a task to \(group.quadrant.title)")
                }
                ForEach(group.tasks) { task in row(task, showFlags: false) }
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(group.quadrant.title, systemImage: group.quadrant.symbol)
                            .foregroundStyle(quadrantColor(group.quadrant))
                        Spacer()
                        Text("\(group.tasks.count)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Text(group.quadrant.hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .headerProminence(.increased)
        }
        if !matrix.done.isEmpty {
            Section {
                ForEach(matrix.done) { task in row(task, showFlags: false) }
            } header: {
                Text("Done").foregroundStyle(.green)
            }
            .headerProminence(.increased)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !store.query.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView.search(text: store.query)
        } else if store.isFiltered {
            ContentUnavailableView("No matching tasks", systemImage: "line.3.horizontal.decrease.circle", description: Text("Nothing open matches this filter."))
        } else {
            ContentUnavailableView("No tasks", systemImage: "checklist", description: Text("Tap + to add one, or capture it with the lightning."))
        }
    }

    // MARK: - Row

    private func row(_ task: TaskItem, showFlags: Bool = true) -> some View {
        TasksRow(task: task, today: today, showFlags: showFlags, onToggle: { toggle(task) }, onOpen: { editing = .edit(task.id) })
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button { toggle(task) } label: {
                    if task.isDone {
                        Label("Reopen", systemImage: "arrow.uturn.backward")
                    } else {
                        Label("Done", systemImage: "checkmark")
                    }
                }
                .tint(task.isDone ? .gray : .green)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { deleting = task } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(.red)
                Button { editing = .edit(task.id) } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(.orange)
            }
            .contextMenu { menu(task) }
    }

    @ViewBuilder
    private func menu(_ task: TaskItem) -> some View {
        Button { toggle(task) } label: {
            if task.isDone {
                Label("Mark not done", systemImage: "arrow.uturn.backward")
            } else {
                Label("Complete", systemImage: "checkmark.circle")
            }
        }
        if !task.isClosed {
            Button {
                logMinutes = ""
                logging = task
            } label: {
                Label("Complete and log time", systemImage: "timer")
            }
        }
        Button { editing = .edit(task.id) } label: {
            Label("Edit", systemImage: "pencil")
        }
        Menu {
            ForEach(TaskQuadrant.allCases) { quadrant in
                Button { move(task, to: quadrant) } label: {
                    if task.quadrant == quadrant {
                        Label(quadrant.title, systemImage: "checkmark")
                    } else {
                        Text(quadrant.title)
                    }
                }
                .disabled(task.quadrant == quadrant)
            }
        } label: {
            Label("Move to", systemImage: "square.grid.2x2")
        }
        if !task.isClosed {
            Button { slotsTaskID = task.id } label: {
                Label(task.isScheduled ? "Find another slot" : "Suggest a slot", systemImage: "calendar.badge.plus")
            }
        }
        if task.isScheduled {
            Button { unschedule(task) } label: {
                Label("Unschedule", systemImage: "calendar.badge.minus")
            }
        }
        Divider()
        Button(role: .destructive) { deleting = task } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker("Show", selection: $store.focus) {
                    ForEach(TasksStore.Focus.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                Picker(selection: $store.areaFilter) {
                    Text("All areas").tag(String?.none)
                    ForEach(areas.areas) { area in
                        Text(area.name).tag(Optional(area.id))
                    }
                } label: {
                    Label(areas.area(store.areaFilter)?.name ?? "All areas", systemImage: "square.grid.2x2")
                }
                .pickerStyle(.menu)
                Toggle(isOn: $store.includeClosed) {
                    Label("Show completed", systemImage: "checkmark.circle")
                }
            } label: {
                Label("Filter", systemImage: hasFilter ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel("Filter tasks")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { editing = .new(nil) } label: {
                Label("New task", systemImage: "plus")
            }
            .accessibilityLabel("New task")
        }
    }

    private var hasFilter: Bool { store.focus != .all || store.areaFilter != nil || store.includeClosed }

    private func headerColor(_ section: TasksDueSection) -> Color {
        switch section {
        case .overdue: .red
        case .none: .secondary
        case .done: .green
        default: .primary
        }
    }

    private func quadrantColor(_ quadrant: TaskQuadrant) -> Color {
        switch quadrant {
        case .doFirst: .red
        case .schedule: .orange
        case .delegate: .blue
        case .eliminate: .secondary
        }
    }

    // MARK: - Actions

    private func reload() {
        Task { await store.load() }
    }

    private func toggle(_ task: TaskItem) {
        tapTrigger += 1
        if task.isDone {
            Task {
                await perform {
                    let reopened = try await store.setStatus(task, .todo)
                    return ToastMessage(text: "Reopened “\(reopened.title)”")
                }
            }
        } else {
            complete(task, minutes: nil)
        }
    }

    private func complete(_ task: TaskItem, minutes: Int?) {
        let previous = task.status == .done ? TaskItemStatus.todo : task.status
        Task {
            let ok = await perform {
                let done = try await store.complete(task, minutes: minutes)
                successTrigger += 1
                let logged = minutes ?? done.estimatedMinutes
                let suffix = logged.map { ", \(TasksFormat.minutes($0)) logged" } ?? ""
                return ToastMessage(text: "Completed “\(done.title)”\(suffix)", undo: { undoComplete(done, to: previous) })
            }
            guard ok else { return }
            // Let the tick show in place, then the row leaves the list.
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.smooth) { store.endLinger(task.id) }
        }
    }

    private func undoComplete(_ task: TaskItem, to status: TaskItemStatus) {
        Task {
            await perform {
                _ = try await store.setStatus(task, status)
                return ToastMessage(text: "Reopened “\(task.title)”")
            }
        }
    }

    private func move(_ task: TaskItem, to quadrant: TaskQuadrant) {
        Task {
            await perform {
                _ = try await store.move(task, to: quadrant)
                return ToastMessage(text: "Moved to \(quadrant.title)")
            }
        }
    }

    private func unschedule(_ task: TaskItem) {
        Task {
            await perform {
                _ = try await store.unschedule(task.id)
                return ToastMessage(text: "Unscheduled “\(task.title)”")
            }
        }
    }

    private func delete(_ task: TaskItem) {
        Task {
            await perform {
                try await store.delete(task)
                return ToastMessage(text: "Deleted “\(task.title)”")
            }
        }
    }

    @discardableResult
    private func perform(_ work: () async throws -> ToastMessage) async -> Bool {
        do {
            toast = try await work()
            return true
        } catch is CancellationError {
            return false
        } catch APIError.signedOut {
            return false
        } catch {
            toast = ToastMessage(text: error.localizedDescription, isError: true)
            return false
        }
    }
}

/// The slot sheet opened from a row's context menu.
struct TasksSlotsTarget: Identifiable {
    let id: String
}
