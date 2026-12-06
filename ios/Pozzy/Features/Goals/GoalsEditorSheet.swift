import SwiftUI

enum GoalsEditorTarget: Identifiable, Hashable {
    case new
    case edit(String)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let id): id
        }
    }
}

/// Create or edit a weekly goal: title, area, an optional target (which makes it a counter),
/// progress, notes and done. A new goal lands in the week on screen.
struct GoalsEditorSheet: View {
    let store: GoalsStore
    let target: GoalsEditorTarget
    let onFinish: (ToastMessage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AreasStore.self) private var areas

    @State private var title = ""
    @State private var areaID: String?
    @State private var targetText = ""
    @State private var current: Double = 0
    @State private var notes = ""
    @State private var done = false
    @State private var busy = false
    @State private var errorText: String?
    @State private var confirmDelete = false
    @State private var filled = false
    @FocusState private var titleFocused: Bool

    private var goalID: String? {
        if case .edit(let id) = target { return id }
        return nil
    }

    private var goal: GoalsWeeklyGoal? { goalID.flatMap { store.goal(id: $0) } }
    private var isNew: Bool { goalID == nil }
    private var targetValue: Double? { GoalsFormat.parseNumber(targetText) }
    private var targetInvalid: Bool {
        !targetText.trimmingCharacters(in: .whitespaces).isEmpty && (targetValue ?? -1) < 0
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !targetInvalid && !busy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                        .font(.body.weight(.medium))
                        .focused($titleFocused)
                    Picker(selection: $areaID) {
                        Text("None").tag(String?.none)
                        ForEach(areas.areas) { area in
                            Text(area.name).tag(Optional(area.id))
                        }
                    } label: {
                        Label("Area", systemImage: "square.grid.2x2")
                    }
                } footer: {
                    if isNew {
                        Text("For \(GoalsFormat.weekTitle(store.weekStart, current: store.currentWeek).lowercased()), \(GoalsFormat.weekRange(store.weekStart)).")
                    }
                }

                Section {
                    LabeledContent {
                        TextField("None", text: $targetText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Label("Target", systemImage: "number")
                    }
                    if let targetValue, targetValue > 0, !isNew {
                        Stepper(value: $current, in: 0...max(targetValue * 10, 1000), step: 1) {
                            HStack {
                                Label("Progress", systemImage: "chart.bar")
                                    .labelStyle(.titleAndIcon)
                                Spacer(minLength: 8)
                                Text("\(GoalsFormat.number(current)) of \(GoalsFormat.number(targetValue))")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                } footer: {
                    if targetInvalid {
                        Text("The target is a number of zero or more.").foregroundStyle(.red)
                    } else {
                        Text("A target turns the goal into a counter you step up during the week. It ticks itself off when the target is reached.")
                    }
                }

                Section {
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...8)
                }

                if !isNew {
                    Section {
                        Toggle(isOn: $done) {
                            Label("Done", systemImage: "checkmark.circle")
                        }
                    }
                    Section {
                        Button("Delete goal", role: .destructive) { confirmDelete = true }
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
            .navigationTitle(isNew ? "New weekly goal" : "Edit goal")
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
            .confirmationDialog("Delete this goal?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete goal", role: .destructive) { delete() }
            } message: {
                Text(goal?.title ?? "")
            }
            .disabled(busy)
        }
        .presentationDetents(isNew ? [.medium, .large] : [.large])
        .onAppear(perform: fill)
        .interactiveDismissDisabled(busy)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let goal else {
            titleFocused = true
            return
        }
        title = goal.title
        areaID = goal.areaId
        targetText = goal.targetValue.map { GoalsFormat.number($0) } ?? ""
        current = goal.currentValue
        notes = goal.notes ?? ""
        done = goal.done
    }

    private func save() {
        guard canSave else { return }
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        var body = GoalsGoalBody(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            areaId: areaID,
            targetValue: targetValue,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes
        )
        if let goal {
            if current != goal.currentValue { body.currentValue = current }
            if done != goal.done { body.done = done }
        }
        busy = true
        errorText = nil
        Task {
            defer { busy = false }
            do {
                if let goalID {
                    let saved = try await store.updateGoal(goalID, body)
                    onFinish(ToastMessage(text: "Saved “\(saved.title)”"))
                } else {
                    let created = try await store.createGoal(body)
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
        guard let goal else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.deleteGoal(goal)
                onFinish(ToastMessage(text: "Deleted “\(goal.title)”"))
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}
