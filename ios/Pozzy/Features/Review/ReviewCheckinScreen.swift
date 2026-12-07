import SwiftUI

/// The Sunday check-in for one week, as a sheet: the week (stars and four scores), context
/// (tags and two lines), one page per habit picked for the check-in, and next week. Saves as
/// it goes; Submit marks it done. `onDone` gets a line for the toast underneath.
struct ReviewCheckinSheet: View {
    let week: Day
    let onDone: (String) -> Void

    var body: some View {
        NavigationStack {
            StoreHost({ ReviewCheckinStore(api: $0, week: week) }) { store in
                ReviewCheckinFlow(store: store, onDone: onDone)
            }
        }
    }
}

struct ReviewCheckinFlow: View {
    enum Step: Hashable {
        case week, context, habit(String), noHabits, next
    }

    @Bindable var store: ReviewCheckinStore
    let onDone: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(HabitsStore.self) private var habits
    @Environment(AreasStore.self) private var areas
    @State private var step = 0
    @State private var choosingHabits = false
    @State private var addingTag = false
    @State private var newTag = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var success = 0

    private var steps: [Step] {
        guard let checkin = store.checkin else { return [] }
        let habitSteps: [Step] = checkin.habits.isEmpty ? [.noHabits] : checkin.habits.map { .habit($0.id) }
        return [.week, .context] + habitSteps + [.next]
    }

    var body: some View {
        Group {
            if let checkin = store.checkin {
                content(checkin)
            } else if let error = store.errorMessage {
                LoadErrorView(title: "Could not load the check-in", message: error) { await store.load() }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(store.checkin.map { "Week \($0.weekNumber)" } ?? "Check-in")
        .navigationSubtitle(store.checkin?.rangeLabel ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task { if !store.hasLoaded { await store.load() } }
        .onChange(of: store.draft) { store.changed() }
        .onChange(of: store.answers) { store.changed() }
        // A swipe down skips Close, so save whatever is left on the way out.
        .onDisappear { Task { try? await store.flush() } }
        .sheet(isPresented: $choosingHabits, onDismiss: { Task { await store.load() } }) {
            ReviewHabitPicker()
        }
        .alert("Could not save", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("Close anyway", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
        .sensoryFeedback(.success, trigger: success)
    }

    // MARK: - Layout

    private func content(_ checkin: ReviewCheckin) -> some View {
        let steps = self.steps
        let index = min(step, steps.count - 1)
        return Group {
            switch steps[index] {
            case .week: weekStep(checkin)
            case .context: contextStep(checkin)
            case .habit(let id):
                if let habit = checkin.habits.first(where: { $0.id == id }) { habitStep(habit, checkin) }
            case .noHabits: noHabitsStep
            case .next: nextStep(checkin)
            }
        }
        .listStyle(.insetGrouped)
        .id(steps[index])
        .transition(.opacity)
        .disabled(store.locked)
        .safeAreaInset(edge: .bottom) { bottomBar(index: index, count: steps.count) }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", action: close)
                .disabled(busy)
        }
        ToolbarItem(placement: .topBarTrailing) {
            saveIndicator
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { choosingHabits = true } label: { Label("Choose habits", systemImage: "checklist") }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("More")
            .disabled(store.locked)
        }
    }

    @ViewBuilder
    private var saveIndicator: some View {
        switch store.saveState {
        case .saving:
            ProgressView().controlSize(.small)
        case .saved:
            Image(systemName: "checkmark.icloud")
                .foregroundStyle(.secondary)
                .accessibilityLabel("Saved")
        case .failed(let message):
            Button { problem = message } label: {
                Image(systemName: "exclamationmark.icloud").foregroundStyle(.red)
            }
            .accessibilityLabel("Not saved")
        case .idle:
            EmptyView()
        }
    }

    private func bottomBar(index: Int, count: Int) -> some View {
        let isLast = index == count - 1
        return HStack(spacing: 14) {
            Button { go(to: index - 1) } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .disabled(index == 0)
            .opacity(index == 0 ? 0 : 1)
            .accessibilityLabel("Back")

            VStack(spacing: 4) {
                ProgressView(value: Double(index + 1), total: Double(max(count, 1)))
                Text("\(index + 1) of \(count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Button {
                if isLast { finish() } else { go(to: index + 1) }
            } label: {
                Group {
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Text(isLast ? (store.isSubmitted || store.locked ? "Done" : "Submit") : "Next")
                    }
                }
                .font(.body.weight(.semibold))
                .frame(minWidth: 84)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(busy)
            .accessibilityIdentifier("review-next")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - Steps

    private func weekStep(_ checkin: ReviewCheckin) -> some View {
        List {
            if store.locked { Section { ReviewLockedNotice() } }
            if let completion = ReviewFormat.percent(checkin.overview.completion) {
                Section {
                    Text(checkin.weekEnd >= Day.today()
                         ? "So far you did \(completion) of your habits this week."
                         : "You did \(completion) of your habits this week.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                ReviewStarPicker(rating: $store.draft.rating)
            } header: {
                Text("How was the week?")
            } footer: {
                Text("Tap a star again to clear it.")
            }
            Section("How did you feel?") {
                ReviewScoreRow(title: "Energy", value: $store.draft.energy)
                ReviewScoreRow(title: "Sleep", value: $store.draft.sleep)
                ReviewScoreRow(title: "Stress", value: $store.draft.stress)
                ReviewScoreRow(title: "Mood", value: $store.draft.mood)
            }
        }
    }

    private func contextStep(_ checkin: ReviewCheckin) -> some View {
        let custom = store.draft.tags.filter { !checkin.tagSuggestions.contains($0) }
        return List {
            if store.locked { Section { ReviewLockedNotice() } }
            Section {
                WrapLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(checkin.tagSuggestions + custom, id: \.self) { tag in
                        ReviewChip(label: tag, selected: store.draft.tags.contains(tag)) {
                            toggle(tag, in: &store.draft.tags)
                        }
                    }
                    Button {
                        newTag = ""
                        addingTag = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus").font(.caption.weight(.bold))
                            Text("Add")
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.4)))
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add a tag")
                }
                .padding(.vertical, 4)
            } header: {
                Text("What was the week like?")
            } footer: {
                Text("Pick any that fit, or add your own.")
            }
            Section("The week in one line") {
                TextField("What stood out?", text: $store.draft.weekNote, axis: .vertical)
                    .lineLimit(1...4)
                    .accessibilityIdentifier("review-week-note")
            }
            Section("The weekend in one line") {
                TextField("How did the weekend go?", text: $store.draft.weekendNote, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .alert("New tag", isPresented: $addingTag) {
            TextField("moving house", text: $newTag)
                .textInputAutocapitalization(.never)
            Button("Add") { addTag() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func habitStep(_ habit: ReviewCheckinHabit, _ checkin: ReviewCheckin) -> some View {
        let tint = areas.color(habit.tracker.areaId)
        let id = habit.id
        return List {
            if store.locked { Section { ReviewLockedNotice() } }
            Section {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tint.opacity(0.14))
                        .frame(width: 44, height: 44)
                        .overlay {
                            Image(systemName: HabitFormat.symbols[habit.tracker.icon ?? ""] ?? "checkmark.circle")
                                .font(.system(size: 20))
                                .foregroundStyle(tint)
                        }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.tracker.name).font(.title3.weight(.semibold))
                        Text(habit.summary).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
                ReviewDayGrid(habit: habit, tint: tint, today: Day.today(), ticking: store.ticking, canTick: !store.locked) { day in
                    tick(habit, on: day)
                }
                if habit.flags.isEmpty {
                    Text("Nothing stood out this week. Worth a word anyway: what kept it where it is?")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(habit.flags) { flag in
                        Label {
                            Text(flag.text)
                        } icon: {
                            Image(systemName: flag.kind.symbol).foregroundStyle(flag.kind.color)
                        }
                        .font(.subheadline)
                    }
                }
                ForEach(habit.notes, id: \.date) { note in
                    Label {
                        Text("\(note.weekday), \(note.state.label): \(Text(note.note).italic())")
                    } icon: {
                        Image(systemName: "text.quote").foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            }

            Section("Got in the way") {
                reasonChips(checkin.reasons.blockers, selected: store.answer(for: id).blockers, tint: .orange) { code in
                    toggle(code, in: &store.answers[id, default: ReviewAnswerDraft()].blockers)
                }
            }
            Section("Helped") {
                reasonChips(checkin.reasons.helpers, selected: store.answer(for: id).helpers, tint: .green) { code in
                    toggle(code, in: &store.answers[id, default: ReviewAnswerDraft()].helpers)
                }
            }
            Section("Note") {
                TextField("Anything to add?", text: Binding(
                    get: { store.answer(for: id).note },
                    set: { store.answers[id, default: ReviewAnswerDraft()].note = $0 }
                ), axis: .vertical)
                .lineLimit(1...5)
                .accessibilityIdentifier("review-habit-note")
            }
        }
    }

    private func reasonChips(_ reasons: [ReviewReason], selected: [String], tint: Color, toggle: @escaping (String) -> Void) -> some View {
        WrapLayout(spacing: 8, lineSpacing: 8) {
            ForEach(reasons) { reason in
                ReviewChip(label: reason.label, selected: selected.contains(reason.code), tint: tint) { toggle(reason.code) }
            }
        }
        .padding(.vertical, 4)
    }

    private var noHabitsStep: some View {
        List {
            Section {
                ContentUnavailableView {
                    Label("No habits picked", systemImage: "checklist")
                } description: {
                    Text("Pick the habits this check-in should ask about. You can also switch it on in a habit's editor.")
                } actions: {
                    Button("Choose habits") { choosingHabits = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func nextStep(_ checkin: ReviewCheckin) -> some View {
        List {
            if store.locked { Section { ReviewLockedNotice() } }
            if let last = checkin.lastIntent {
                Section {
                    Text("“\(last)”")
                    Picker("Did you keep it?", selection: $store.draft.intentKept) {
                        ForEach(ReviewFormat.intentChoices, id: \.code) { choice in
                            Text(choice.label).tag(Optional(choice.code))
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Last week you planned")
                }
            }
            Section {
                TextField("Gym before class on Tuesday", text: $store.draft.intentNext, axis: .vertical)
                    .lineLimit(1...3)
                    .accessibilityIdentifier("review-intent-next")
            } header: {
                Text("One thing for next week")
            } footer: {
                Text("It shows on Today all next week.")
            }
            Section("Anything else") {
                TextField("Optional", text: $store.draft.otherNote, axis: .vertical)
                    .lineLimit(2...6)
            }
            Section {
            } footer: {
                Text(store.isSubmitted
                     ? "Submitted. Changes keep saving until the report goes out."
                     : ReviewFormat.reportPromise(for: store.week))
            }
        }
    }

    // MARK: - Actions

    private func go(to target: Int) {
        Task { try? await store.flush() }
        withAnimation(.snappy) { step = max(0, min(target, steps.count - 1)) }
    }

    private func toggle(_ value: String, in list: inout [String]) {
        if let index = list.firstIndex(of: value) {
            list.remove(at: index)
        } else {
            list.append(value)
        }
    }

    private func addTag() {
        let tag = newTag.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !tag.isEmpty, tag.count <= 30, !store.draft.tags.contains(tag) else { return }
        store.draft.tags.append(tag)
    }

    private func tick(_ habit: ReviewCheckinHabit, on day: Day) {
        Task {
            do {
                try await store.toggle(habit, on: day)
                await habits.load()
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func close() {
        busy = true
        Task {
            do {
                try await store.flush()
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
            busy = false
        }
    }

    private func finish() {
        guard !store.locked else { return dismiss() }
        let wasSubmitted = store.isSubmitted
        busy = true
        Task {
            do {
                if wasSubmitted {
                    try await store.flush()
                    onDone("Check-in updated")
                } else {
                    try await store.submit()
                    success += 1
                    onDone("Check-in done. " + ReviewFormat.reportPromise(for: store.week))
                }
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
            busy = false
        }
    }
}

/// Which habits the check-in asks about: the same switch as in the habit editor.
struct ReviewHabitPicker: View {
    @Environment(HabitsStore.self) private var habits
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(habits.active) { habit in
                        Toggle(isOn: Binding(
                            get: { habit.askInReview },
                            set: { on in set(habit, on) }
                        )) {
                            HStack(spacing: 12) {
                                HabitIcon(habit: habit, size: 32)
                                Text(habit.name)
                            }
                        }
                    }
                } footer: {
                    Text("Each Sunday the check-in asks what got in the way of these, or what helped. A few you most want to understand work best.")
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Habits to ask about")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) { dismiss() }
                }
            }
            .task { if !habits.hasLoaded { await habits.load() } }
        }
    }

    private func set(_ habit: Habit, _ on: Bool) {
        Task {
            do {
                try await habits.setAskInReview(habit.id, on)
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
