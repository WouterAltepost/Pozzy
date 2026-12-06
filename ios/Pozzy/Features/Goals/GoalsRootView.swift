import SwiftUI

/// Goals: today's and tomorrow's three do's (tick, edit in place, add, suggest) and the weekly
/// goals of a week, with the arrows to look at other weeks.
struct GoalsRootView: View {
    var body: some View {
        StoreHost(GoalsStore.init) { store in
            GoalsScreen(store: store)
        }
        .navigationTitle("Goals")
    }
}

struct GoalsScreen: View {
    let store: GoalsStore

    @Environment(\.scenePhase) private var scenePhase
    @State private var editing: GoalsEditorTarget?
    @State private var deletingGoal: GoalsWeeklyGoal?
    @State private var suggesting: Set<Day> = []
    @State private var rollingOver = false
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0
    @State private var successTrigger = 0

    var body: some View {
        content
            .navigationTitle("Goals")
            .toolbar { toolbar }
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active, store.hasLoaded { Task { await store.load() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .captureCreatedRecord)) { note in
                if (note.object as? CaptureKind) == .goal { Task { await store.load() } }
            }
            .sheet(item: $editing) { target in
                GoalsEditorSheet(store: store, target: target) { message in
                    toast = message
                }
            }
            .confirmationDialog("Delete this goal?", isPresented: Binding(get: { deletingGoal != nil }, set: { if !$0 { deletingGoal = nil } }), titleVisibility: .visible, presenting: deletingGoal) { goal in
                Button("Delete goal", role: .destructive) { deleteGoal(goal) }
            } message: { goal in
                Text(goal.title)
            }
            .toast($toast)
            .sensoryFeedback(.success, trigger: successTrigger)
            .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load goals", message: error) { await store.load() }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var list: some View {
        List {
            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }
            daySection(store.today, name: "Today")
            daySection(store.tomorrow, name: "Tomorrow")
            goalsSection
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.load() }
    }

    // MARK: - Do's

    @ViewBuilder
    private func daySection(_ day: Day, name: String) -> some View {
        let items = store.dos(on: day)
        Section {
            ForEach(items) { item in
                GoalsDoRow(item: item, onToggle: { toggleDo(item) }, onRename: { renameDo(item, to: $0) })
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { toggleDo(item) } label: {
                            Label(item.done ? "Undo" : "Done", systemImage: item.done ? "arrow.uturn.backward" : "checkmark")
                        }
                        .tint(item.done ? .gray : .green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button { deleteDo(item) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)
                    }
                    .contextMenu {
                        Button { toggleDo(item) } label: {
                            Label(item.done ? "Mark not done" : "Mark done", systemImage: item.done ? "circle" : "checkmark.circle")
                        }
                        if day == store.today {
                            Button { moveDo(item, to: store.tomorrow) } label: {
                                Label("Move to tomorrow", systemImage: "arrow.turn.down.right")
                            }
                        }
                        Button(role: .destructive) { deleteDo(item) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }
            GoalsAddDoRow(day: day, dayName: name.lowercased(), count: items.count) { title in
                await addDo(title, on: day)
            }
            suggestionRows(day)
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text(name)
                Spacer()
                Text(dayMeta(day, items: items))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .headerProminence(.increased)
    }

    private func dayMeta(_ day: Day, items: [GoalsDailyDo]) -> String {
        let date = GoalsFormat.shortDay(day)
        guard !items.isEmpty else { return date }
        return "\(date) · \(items.filter(\.done).count) of \(items.count)"
    }

    @ViewBuilder
    private func suggestionRows(_ day: Day) -> some View {
        if let result = store.suggestions[day] {
            if result.suggestions.isEmpty {
                Text("Nothing to suggest: no open tasks, deadlines or unfinished do's.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(result.suggestions) { suggestion in
                HStack(spacing: 12) {
                    Image(systemName: result.byClaude ? "sparkles" : "lightbulb")
                        .foregroundStyle(.secondary)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(suggestion.title)
                            .lineLimit(2)
                        if let reason = suggestion.reason, !reason.isEmpty {
                            Text(reason)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    Button { accept(suggestion, for: day) } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Add \(suggestion.title)")
                }
            }
            HStack {
                Text(result.byClaude ? "Picked by Claude" : "Picked by rules")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Hide") { store.hideSuggestions(for: day) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Hide suggestions")
            }
            .font(.subheadline)
        } else {
            Button { suggest(for: day) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "wand.and.sparkles")
                        .frame(width: 28)
                    Text("Suggest do's")
                    if suggesting.contains(day) {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(suggesting.contains(day))
        }
    }

    // MARK: - Weekly goals

    @ViewBuilder
    private var goalsSection: some View {
        Section {
            weekNavigator
            if store.isLoadingWeek && store.goals.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            } else if store.goals.isEmpty {
                Text("No goals for this week yet. Add one, or finalize a weekly review to draft them.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.goals) { goal in
                GoalsGoalRow(goal: goal, onToggle: { toggleGoal(goal) }, onOpen: { editing = .edit(goal.id) }, onStep: { step(goal, by: $0) })
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { toggleGoal(goal) } label: {
                            Label(goal.done ? "Undo" : "Done", systemImage: goal.done ? "arrow.uturn.backward" : "checkmark")
                        }
                        .tint(goal.done ? .gray : .green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button { deletingGoal = goal } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)
                        Button { editing = .edit(goal.id) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.orange)
                    }
                    .contextMenu {
                        Button { toggleGoal(goal) } label: {
                            Label(goal.done ? "Mark not done" : "Mark done", systemImage: goal.done ? "circle" : "checkmark.circle")
                        }
                        Button { editing = .edit(goal.id) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        Button(role: .destructive) { deletingGoal = goal } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }
            Button { editing = .new } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 24))
                        .frame(width: 28)
                    Text("New goal")
                }
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text("Weekly goals")
                Spacer()
                if !store.goals.isEmpty {
                    Text("\(store.goals.filter(\.done).count) of \(store.goals.count) done")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .headerProminence(.increased)
    }

    private var weekNavigator: some View {
        HStack(spacing: 8) {
            Button { showWeek(store.weekStart.adding(days: -7)) } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Previous week")

            Spacer(minLength: 0)
            if store.isCurrentWeek {
                weekLabel(detail: GoalsFormat.weekRange(store.weekStart))
            } else {
                Button { showWeek(store.currentWeek) } label: {
                    weekLabel(detail: "\(GoalsFormat.weekRange(store.weekStart)) · back to this week")
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Goes back to this week")
            }
            Spacer(minLength: 0)

            Button { showWeek(store.weekStart.adding(days: 7)) } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Next week")
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private func weekLabel(detail: String) -> some View {
        VStack(spacing: 1) {
            Text(GoalsFormat.weekTitle(store.weekStart, current: store.currentWeek))
                .font(.headline)
                .foregroundStyle(Color.primary)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { rollover() } label: {
                    Label("Run rollover now", systemImage: "arrow.trianglehead.2.clockwise")
                }
                .disabled(rollingOver)
                if !store.isCurrentWeek {
                    Button { showWeek(store.currentWeek) } label: {
                        Label("Back to this week", systemImage: "calendar")
                    }
                }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
            .accessibilityLabel("More goal actions")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { editing = .new } label: {
                Label("New weekly goal", systemImage: "plus")
            }
            .accessibilityLabel("New weekly goal")
        }
    }

    // MARK: - Actions

    private func addDo(_ title: String, on day: Day) async -> Bool {
        await perform { try await store.createDo(on: day, title: title) } != nil
    }

    private func toggleDo(_ item: GoalsDailyDo) {
        tapTrigger += 1
        Task {
            let updated = await perform { try await store.toggleDo(item) }
            guard let updated else { return }
            if updated.done, updated.taskId != nil {
                toast = ToastMessage(text: "Done, and its task is completed too")
            }
            let all = store.dos(on: updated.date)
            if updated.done, !all.isEmpty, all.allSatisfy(\.done) { successTrigger += 1 }
        }
    }

    private func renameDo(_ item: GoalsDailyDo, to title: String) {
        Task { await perform { try await store.renameDo(item, to: title) } }
    }

    private func deleteDo(_ item: GoalsDailyDo) {
        tapTrigger += 1
        Task {
            let ok = await perform { try await store.deleteDo(item) } != nil
            if ok {
                toast = ToastMessage(text: "Deleted “\(item.title)”", undo: {
                    Task { await perform { try await store.restoreDo(item) } }
                })
            }
        }
    }

    /// Tomorrow gets a new do with the same title and link; today's one goes.
    private func moveDo(_ item: GoalsDailyDo, to day: Day) {
        Task {
            let moved: Void? = await perform {
                try await store.createDo(on: day, title: item.title, taskId: item.taskId)
                try await store.deleteDo(item)
            }
            if moved != nil { toast = ToastMessage(text: "Moved “\(item.title)” to tomorrow") }
        }
    }

    private func suggest(for day: Day) {
        suggesting.insert(day)
        Task {
            await perform { try await store.suggest(for: day) }
            suggesting.remove(day)
        }
    }

    private func accept(_ suggestion: GoalsDoSuggestion, for day: Day) {
        tapTrigger += 1
        Task { await perform { try await store.accept(suggestion, for: day) } }
    }

    private func rollover() {
        rollingOver = true
        Task {
            if let message = await perform({ try await store.rollover() }) {
                toast = ToastMessage(text: message)
            }
            rollingOver = false
        }
    }

    private func toggleGoal(_ goal: GoalsWeeklyGoal) {
        tapTrigger += 1
        Task {
            let updated = await perform { try await store.toggleGoal(goal) }
            if updated?.done == true { successTrigger += 1 }
        }
    }

    private func step(_ goal: GoalsWeeklyGoal, by delta: Double) {
        tapTrigger += 1
        Task {
            let updated = await perform { try await store.step(goal, by: delta) }
            if let updated, updated.done, !goal.done {
                successTrigger += 1
                toast = ToastMessage(text: "“\(updated.title)” reached its target")
            }
        }
    }

    private func deleteGoal(_ goal: GoalsWeeklyGoal) {
        Task {
            if await perform({ try await store.deleteGoal(goal) }) != nil {
                toast = ToastMessage(text: "Deleted “\(goal.title)”")
            }
        }
    }

    private func showWeek(_ start: Day) {
        Task { await perform { try await store.showWeek(start) } }
    }

    /// Runs a write; failures show as an error toast. Nil means it failed.
    @discardableResult
    private func perform<T>(_ work: () async throws -> T) async -> T? {
        do {
            return try await work()
        } catch is CancellationError {
            return nil
        } catch APIError.signedOut {
            return nil
        } catch {
            toast = ToastMessage(text: error.localizedDescription, isError: true)
            return nil
        }
    }
}
