import SwiftUI

/// Check-in for one habit on one day: done, not done or skipped, the exact value for counts and
/// numbers, and a note. Saving writes value, status and note in one call; Clear removes the day.
struct CheckInSheet: View {
    enum Mode: Hashable { case done, notDone, skip }

    let habit: Habit
    let day: Day
    let today: Day
    let onSave: (EntryStatus, Double, String) async -> Bool
    let onClear: () async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .done
    @State private var value: Double = 0
    @State private var note = ""
    @State private var busy = false
    @FocusState private var noteFocused: Bool

    private var cell: HabitDay? { habit.cell(on: day) }
    private var step: Double { habit.type == .duration ? 5 : 1 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Status", selection: $mode) {
                        if habit.isBool {
                            Text("Done").tag(Mode.done)
                            Text("Not done").tag(Mode.notDone)
                        } else {
                            Text("Log").tag(Mode.done)
                        }
                        Text("Skip").tag(Mode.skip)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    Text(footer)
                }

                if mode == .done && !habit.isBool {
                    Section("Value") {
                        HStack {
                            Button { value = max(0, value - step) } label: {
                                Image(systemName: "minus.circle.fill").font(.title2)
                            }
                            .accessibilityLabel("Decrease value")
                            TextField("0", value: $value, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
                            Button { value += step } label: {
                                Image(systemName: "plus.circle.fill").font(.title2)
                            }
                            .accessibilityLabel("Increase value")
                        }
                        .buttonStyle(.borderless)
                        if let target = habit.targetValue {
                            LabeledContent("Goal", value: "\(HabitFormat.number(target)) \(habit.unitLabel) per \(habit.targetPeriod.rawValue)")
                        }
                    }
                }

                Section("Note") {
                    TextField("Optional", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($noteFocused)
                }

                if cell?.hasEntry == true {
                    Section {
                        Button("Clear this day", role: .destructive) {
                            run { await onClear() }
                        }
                    }
                }
            }
            .navigationTitle(habit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) { run { await save() } }
                        .disabled(busy)
                }
            }
            .disabled(busy)
        }
        .presentationDetents(habit.isBool ? [.medium, .large] : [.large])
        .onAppear(perform: fill)
    }

    private var footer: String {
        let dayLabel = day == today ? "Today" : HabitFormat.shortDay(day)
        return "\(dayLabel) · \(habit.scheduleLabel)"
    }

    private func fill() {
        note = cell?.note ?? ""
        let current = cell?.status == .skipped ? 0 : (cell?.value ?? 0)
        if cell?.status == .skipped {
            mode = .skip
        } else if habit.isBool {
            mode = current > 0 ? .done : .notDone
        } else {
            mode = .done // a value habit opens on Log with its number ready
        }
        value = current
    }

    private func save() async -> Bool {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        switch mode {
        case .skip:
            return await onSave(.skipped, 0, trimmed)
        case .notDone:
            // Not done with a note keeps the note on a 0 entry; without one the day is cleared.
            return trimmed.isEmpty ? await onClear() : await onSave(.done, 0, trimmed)
        case .done:
            return await onSave(.done, habit.isBool ? 1 : max(0, value), trimmed)
        }
    }

    private func run(_ work: @escaping () async -> Bool) {
        busy = true
        Task {
            let ok = await work()
            busy = false
            if ok { dismiss() }
        }
    }
}
