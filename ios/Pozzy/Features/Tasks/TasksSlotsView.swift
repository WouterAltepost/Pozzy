import SwiftUI

/// "Suggest a slot": the free slots the API finds for a task (deterministic; Claude only ranks
/// them when AI is on), Accept to schedule one, or pick a time yourself. Pushed from the task
/// editor, or the root of its own sheet from a row's context menu.
struct TasksSlotsView: View {
    let store: TasksStore
    let taskID: String
    var showsClose = false
    let onScheduled: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var result: TasksSlotSuggestion?
    @State private var loading = false
    @State private var errorText: String?
    @State private var duration: Int?
    @State private var manualStart = TasksSlotsView.nextHalfHour()
    @State private var busy = false

    private static let lengths = [15, 30, 45, 60, 90, 120, 180, 240]

    private var task: TaskItem? { store.task(id: taskID) }
    private var today: Day { Day.today() }
    private var length: Int { duration ?? result?.durationMinutes ?? task?.estimatedMinutes ?? 60 }
    private var lengthOptions: [Int] { Array(Set(Self.lengths + [length])).sorted() }

    var body: some View {
        Form {
            if let task {
                Section {
                    Text(task.title)
                        .font(.headline)
                        .lineLimit(3)
                    if let start = task.scheduledStart {
                        LabeledContent("Now scheduled", value: TasksFormat.scheduled(start, task.scheduledEnd, today: today))
                        Button("Unschedule", role: .destructive) { unschedule() }
                    }
                }
            }

            Section {
                Picker(selection: Binding(get: { length }, set: { pick($0) })) {
                    ForEach(lengthOptions, id: \.self) { minutes in
                        Text(TasksFormat.minutes(minutes)).tag(minutes)
                    }
                } label: {
                    Label("Length", systemImage: "hourglass")
                }
            }

            suggestions

            Section {
                DatePicker("Start", selection: $manualStart, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                LabeledContent("Ends", value: APIDate.time(manualStart.addingTimeInterval(TimeInterval(length * 60))))
                Button("Schedule at this time") { schedule(start: manualStart, end: manualStart.addingTimeInterval(TimeInterval(length * 60))) }
                    .disabled(busy)
            } header: {
                Text("Pick a time")
            }
        }
        .environment(\.timeZone, Calendar.pozzy.timeZone)
        .environment(\.calendar, Calendar.pozzy)
        .navigationTitle("Suggest a slot")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", role: .close) { dismiss() }
                }
            }
        }
        .disabled(busy)
        .task { await fetch() }
    }

    @ViewBuilder
    private var suggestions: some View {
        Section {
            if loading && result == nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Finding free slots").foregroundStyle(.secondary)
                }
            } else if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Button("Try again") { Task { await fetch() } }
            } else if let result {
                if result.slots.isEmpty {
                    Text("No free slot in the next working days. Pick a time below.")
                        .foregroundStyle(.secondary)
                }
                ForEach(result.slots) { slot in
                    slotRow(slot)
                }
            }
        } header: {
            HStack {
                Text("Suggested")
                if result?.rankedByClaude == true {
                    Spacer()
                    Label("Ranked by Claude", systemImage: "sparkles")
                        .labelStyle(.titleAndIcon)
                }
            }
        } footer: {
            if let result, errorText == nil {
                Text("\(TasksFormat.minutes(result.durationMinutes)), \(result.candidatesConsidered) free \(result.candidatesConsidered == 1 ? "slot" : "slots") considered.")
            }
        }
    }

    private func slotRow(_ slot: TasksSlot) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(slot.dayLabel), \(TasksFormat.timeRange(slot.start, slot.end))")
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                if let reason = slot.reason, !reason.isEmpty {
                    Text(reason)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
            Spacer(minLength: 8)
            Button("Accept") { schedule(start: slot.start, end: slot.end) }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .accessibilityLabel("Accept \(slot.dayLabel) \(TasksFormat.timeRange(slot.start, slot.end))")
        }
    }

    // MARK: - Actions

    private func pick(_ minutes: Int) {
        guard minutes != length else { return }
        duration = minutes
        Task { await fetch() }
    }

    private func fetch() async {
        loading = true
        errorText = nil
        defer { loading = false }
        do {
            result = try await store.suggestSlots(for: taskID, durationMinutes: duration)
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func schedule(start: Date, end: Date) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let task = try await store.schedule(taskID, start: start, end: end)
                let when = task.scheduledStart.map { TasksFormat.scheduled($0, task.scheduledEnd, today: today) } ?? ""
                onScheduled("Scheduled \(when)")
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func unschedule() {
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await store.unschedule(taskID)
                await fetch()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    /// The next :00 or :30 at least ten minutes away, in Amsterdam.
    private static func nextHalfHour(now: Date = .now) -> Date {
        let calendar = Calendar.pozzy
        let soon = now.addingTimeInterval(10 * 60)
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: soon)
        let minute = parts.minute ?? 0
        if minute == 0 || minute == 30 {
            parts.second = 0
        } else if minute < 30 {
            parts.minute = 30
        } else {
            parts.minute = 0
            parts.hour = (parts.hour ?? 0) + 1
        }
        return calendar.date(from: parts) ?? soon
    }
}
