import SwiftUI

/// Weekly review: pick a week, read its numbers, draft the reflection and next week's focus
/// (Claude when it is on, the rules otherwise), add notes, and finalize, which makes next
/// week's goals. A finalized review reads only.
struct ReviewRootView: View {
    var body: some View {
        StoreHost(ReviewStore.init) { store in
            ReviewScreen(store: store)
        }
    }
}

struct ReviewScreen: View {
    let store: ReviewStore

    @Environment(\.scenePhase) private var scenePhase
    @State private var notes = ""
    /// The week the notes field belongs to, and its text as last sent, so a save never goes to
    /// the wrong week and never repeats.
    @State private var notesWeek: Day?
    @State private var savedNotes = ""
    @FocusState private var notesFocused: Bool
    @State private var editing: ReviewFocusEdit?
    @State private var confirmFinalize = false
    @State private var confirmRegenerate = false
    @State private var toast: ToastMessage?
    @State private var success = 0
    @State private var tap = 0

    var body: some View {
        List {
            weekSection
            content
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Weekly review")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { toolbar }
        .refreshable {
            await store.load()
            await store.loadHistory()
        }
        .task {
            if !store.hasLoaded { await store.load() }
            await store.loadHistory()
        }
        .onChange(of: store.review, initial: true) { _, review in
            // Another week's review replaces the field; the same week's only when not typing.
            guard let review, review.weekStart != notesWeek || !notesFocused else { return }
            notes = review.notes ?? ""
            savedNotes = notes
            notesWeek = review.weekStart
        }
        .onChange(of: notesFocused) { _, focused in
            if !focused { saveNotes() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refreshThisWeek() }
        }
        .sheet(item: $editing) { edit in
            ReviewFocusSheet(edit: edit) { item in
                try await saveFocus(edit, item)
            }
        }
        .confirmationDialog("Finalize this review?", isPresented: $confirmFinalize, titleVisibility: .visible) {
            Button("Finalize week") { finalize() }
        } message: {
            Text("Next week's goals are created from the focus list. The review cannot be edited after this.")
        }
        .confirmationDialog("Draft the review again?", isPresented: $confirmRegenerate, titleVisibility: .visible) {
            Button("Regenerate", role: .destructive) { generate() }
        } message: {
            Text("The reflection and next week's focus are replaced by a new draft. Your notes stay.")
        }
        .toast($toast)
        .sensoryFeedback(.success, trigger: success)
        .sensoryFeedback(.impact(weight: .light), trigger: tap)
    }

    // MARK: - Week

    private var weekSection: some View {
        Section {
            HStack(spacing: 8) {
                Button {
                    tap += 1
                    select(store.week.adding(days: -7))
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Previous week")

                VStack(spacing: 2) {
                    Text(ReviewFormat.weekTitle(store.week, thisWeek: store.thisWeek))
                        .font(.headline)
                    Text(ReviewFormat.weekRange(store.week))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if !statusLine.isEmpty {
                        Text(statusLine)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.review?.finalized == true ? Color.green : Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity)

                Button {
                    tap += 1
                    select(store.week.adding(days: 7))
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(store.isThisWeek)
                .accessibilityLabel("Next week")
            }
            .listRowInsets(EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4))
        }
    }

    @ViewBuilder
    private var content: some View {
        if let review = store.review {
            numbersSections(review)
            reflectionSection(review)
            notesSection(review)
            focusSection(review)
            finishSection(review)
        } else if store.hasLoaded {
            emptySection
        } else if let error = store.errorMessage {
            Section {
                LoadErrorView(title: "Could not load the review", message: error) { await store.load() }
            }
        } else {
            Section {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
            .listRowBackground(Color.clear)
        }
    }

    private var emptySection: some View {
        Section {
            ContentUnavailableView {
                Label("No review yet", systemImage: "list.clipboard")
            } description: {
                Text(store.isThisWeek
                     ? "The draft is made on Sunday at 18:00, or generate it now from this week's numbers."
                     : "Generate it now from that week's numbers.")
            } actions: {
                Button {
                    generate()
                } label: {
                    if store.pending == .generate {
                        ProgressView()
                    } else {
                        Text("Generate review")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.pending != nil)
            }
        }
    }

    // MARK: - Numbers

    @ViewBuilder
    private func numbersSections(_ review: ReviewRecord) -> some View {
        if let stats = review.stats {
            Section {
                ReviewTiles(stats: stats)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            } header: {
                Text("Numbers")
            }
            .listSectionSpacing(.compact)

            Section {
                if stats.goals.items.isEmpty {
                    Text("No weekly goals that week")
                        .foregroundStyle(.secondary)
                }
                ForEach(stats.goals.items, id: \.self) { goal in
                    HStack(spacing: 10) {
                        Image(systemName: goal.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(goal.done ? Color.green : Color.secondary)
                            .accessibilityLabel(goal.done ? "Done" : "Not done")
                        Text(goal.title)
                            .foregroundStyle(goal.done ? .secondary : .primary)
                        Spacer(minLength: 8)
                        if let progress = goal.progress {
                            Text(progress)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                NavigationLink {
                    ReviewNumbersView(stats: stats)
                } label: {
                    Text("Habits, hours and more")
                }
                if !review.finalized {
                    Button {
                        refreshStats()
                    } label: {
                        HStack {
                            Label("Refresh numbers", systemImage: "arrow.clockwise")
                            if store.pending == .refreshStats {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(store.pending != nil)
                }
            } header: {
                Text("Weekly goals")
            }
        } else {
            Section("Numbers") {
                Text("The numbers for this review could not be read.")
                    .foregroundStyle(.secondary)
                if !review.finalized {
                    Button("Refresh numbers") { refreshStats() }
                        .disabled(store.pending != nil)
                }
            }
        }
    }

    // MARK: - Reflection and notes

    private func reflectionSection(_ review: ReviewRecord) -> some View {
        Section {
            if store.pending == .generate {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Drafting the review")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            } else if review.paragraphs.isEmpty {
                Text("No reflection yet")
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(review.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph)
                    }
                }
                .padding(.vertical, 4)
                .textSelection(.enabled)
            }
            if !review.finalized {
                Button {
                    confirmRegenerate = true
                } label: {
                    Label("Regenerate draft", systemImage: "sparkles")
                }
                .disabled(store.pending != nil)
            }
        } header: {
            Text("Reflection")
        } footer: {
            if store.pending != .generate, !review.reflectionSource.label.isEmpty {
                Text(review.reflectionSource.label)
            }
        }
    }

    private func notesSection(_ review: ReviewRecord) -> some View {
        Section {
            if review.finalized {
                Text(review.notes?.isEmpty == false ? review.notes! : "No notes")
                    .foregroundStyle(review.notes?.isEmpty == false ? .primary : .secondary)
            } else {
                TextField("What the numbers do not show", text: $notes, axis: .vertical)
                    .lineLimit(3...12)
                    .focused($notesFocused)
                    .accessibilityLabel("Your notes")
                    .accessibilityIdentifier("review-notes")
            }
        } header: {
            Text("Your notes")
        }
    }

    // MARK: - Focus

    private func focusSection(_ review: ReviewRecord) -> some View {
        Section {
            if review.nextWeekFocus.isEmpty {
                Text("Nothing yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(review.nextWeekFocus.enumerated()), id: \.offset) { index, item in
                if review.finalized {
                    ReviewFocusRow(item: item)
                } else {
                    Button {
                        editing = ReviewFocusEdit(index: index, item: item)
                    } label: {
                        ReviewFocusRow(item: item)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { removeFocus(at: index) } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button { editing = ReviewFocusEdit(index: index, item: item) } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        Button(role: .destructive) { removeFocus(at: index) } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
            }
            if !review.finalized {
                Button {
                    editing = ReviewFocusEdit(index: nil, item: ReviewFocusItem(title: ""))
                } label: {
                    Label("Add goal", systemImage: "plus")
                }
                .disabled(store.pending != nil)
            }
        } header: {
            Text("Next week's focus")
        } footer: {
            if !review.finalized {
                Text("Finalizing turns these into next week's goals.")
            }
        }
    }

    @ViewBuilder
    private func finishSection(_ review: ReviewRecord) -> some View {
        if review.finalized {
            Section {
                if !store.createdGoals.isEmpty {
                    NavigationLink {
                        GoalsRootView()
                    } label: {
                        Label(createdLabel, systemImage: "target")
                    }
                }
            } footer: {
                if let at = review.finalizedAt {
                    Text("Finalized \(ReviewFormat.dayTime(at)). A finalized review reads only.")
                } else {
                    Text("Finalized. A finalized review reads only.")
                }
            }
        } else {
            Section {
                Button {
                    notesFocused = false
                    confirmFinalize = true
                } label: {
                    HStack {
                        Spacer()
                        if store.pending == .finalize {
                            ProgressView()
                        } else {
                            Text("Finalize week")
                                .font(.headline)
                        }
                        Spacer()
                    }
                    .frame(minHeight: 34)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .disabled(store.pending != nil)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
    }

    private var createdLabel: String {
        let count = store.createdGoals.count
        return "Created \(count) goal\(count == 1 ? "" : "s") for next week"
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    select(store.thisWeek)
                } label: {
                    Label("This week", systemImage: "calendar")
                }
                .disabled(store.isThisWeek)
                Button {
                    select(store.thisWeek.adding(days: -7))
                } label: {
                    Label("Last week", systemImage: "calendar.badge.clock")
                }
                .disabled(store.week == store.thisWeek.adding(days: -7))
                if !store.history.isEmpty {
                    Section("Reviews") {
                        ForEach(store.history) { item in
                            Button {
                                select(item.weekStart)
                            } label: {
                                Label {
                                    Text("Week \(item.weekStart.isoWeek) · \(ReviewFormat.shortDay(item.weekStart))")
                                    Text(item.finalized ? "Finalized" : "Draft")
                                } icon: {
                                    Image(systemName: item.finalized ? "checkmark.seal" : "pencil.circle")
                                }
                            }
                        }
                    }
                }
            } label: {
                Label("Choose week", systemImage: "calendar")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { notesFocused = false }
        }
    }

    // MARK: - Actions

    private var statusLine: String {
        guard store.hasLoaded else { return "" }
        guard let review = store.review else { return "Not started" }
        if review.finalized { return "Finalized" }
        return "Draft"
    }

    private func select(_ week: Day) {
        saveNotes()
        notesFocused = false
        Task { await store.select(week: week) }
    }

    private func perform(_ work: @escaping () async throws -> String?) {
        Task {
            do {
                if let message = try await work() { toast = ToastMessage(text: message) }
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    /// Sends the notes field when it changed. The store runs writes in order, so a draft or a
    /// finalize asked for right after still sees these notes.
    private func saveNotes() {
        guard let week = notesWeek, notes != savedNotes else { return }
        if let review = store.review, review.weekStart == week, review.finalized { return }
        let text = notes
        let previous = savedNotes
        savedNotes = text
        Task {
            do {
                try await store.saveNotes(text, week: week)
                toast = ToastMessage(text: "Notes saved")
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                if notesWeek == week, savedNotes == text { savedNotes = previous }
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    private func generate() {
        saveNotes()
        notesFocused = false
        tap += 1
        perform {
            try await store.generate()
            return store.review?.reflectionSource == .claude ? "Claude drafted the review" : "Review drafted from the numbers"
        }
    }

    private func refreshStats() {
        tap += 1
        perform {
            try await store.refreshStats()
            return "Numbers refreshed"
        }
    }

    private func finalize() {
        let text = notes
        savedNotes = text
        perform {
            let created = try await store.finalize(notes: text)
            success += 1
            return created.isEmpty ? "Week finalized" : "Week finalized. \(createdLabel)."
        }
    }

    private func saveFocus(_ edit: ReviewFocusEdit, _ item: ReviewFocusItem) async throws {
        var items = store.review?.nextWeekFocus ?? []
        if let index = edit.index, items.indices.contains(index) {
            items[index] = item
        } else {
            items.append(item)
        }
        try await store.saveFocus(items)
    }

    private func removeFocus(at index: Int) {
        guard var items = store.review?.nextWeekFocus, items.indices.contains(index) else { return }
        let removed = items.remove(at: index)
        tap += 1
        perform {
            try await store.saveFocus(items)
            toast = ToastMessage(text: "Removed \(removed.title)", undo: {
                perform {
                    var restored = store.review?.nextWeekFocus ?? []
                    restored.insert(removed, at: min(index, restored.count))
                    try await store.saveFocus(restored)
                    return nil
                }
            })
            return nil
        }
    }
}
