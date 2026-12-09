import SwiftUI

/// Where a session could go: each day of a week with what is already there, the calendar and
/// the warnings from Wouter's rules (they inform, they never block), or a mark that it fits.
/// Tap a day to move there; a day with sessions offers a swap with each. The arrows step to
/// another week of the block. `onMoved` gets the toast for the page.
struct TrainingMoveView: View {
    let store: TrainingStore
    let session: TrainingSession
    let onMoved: (ToastMessage) -> Void

    @State private var weekStart: Day?
    @State private var options: TrainingOptions?
    @State private var error: String?
    @State private var busy = false
    @State private var toast: ToastMessage?
    @State private var swapping: TrainingSwapOption?

    private var shownMonday: Day { options?.weekStart ?? weekStart ?? session.date.monday }
    /// The week of the block on screen, counted from the session's own week.
    private var shownWeek: Int { session.week + session.date.monday.days(until: shownMonday) / 7 }

    var body: some View {
        List {
            Section {
                navigator
            } footer: {
                Text("Warnings follow your rules and never block. Done sessions stay where they are.")
            }

            if let options {
                ForEach(options.days) { day in
                    Section {
                        dayRow(day)
                        ForEach(day.swaps, id: \.session.id) { swap in
                            swapRow(swap)
                        }
                    } header: {
                        dayHeader(day)
                    }
                }
            } else if let error {
                Section {
                    Text(error).foregroundStyle(.red)
                    Button("Try again") { Task { await load() } }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Move \(session.title)")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .toast($toast)
        .task(id: weekStart) { await load() }
        .confirmationDialog(
            swapping.map { "Swap \(session.title) and \($0.session.title)?" } ?? "",
            isPresented: Binding(get: { swapping != nil }, set: { if !$0 { swapping = nil } }),
            titleVisibility: .visible,
            presenting: swapping
        ) { swap in
            Button("Swap") { perform(swap) }
        } message: { swap in
            Text(swapMessage(swap))
        }
    }

    // MARK: - Parts

    private var navigator: some View {
        let first = store.firstMonday
        let last = store.lastMonday
        return HStack(spacing: 8) {
            Button { weekStart = shownMonday.adding(days: -7) } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(first.map { shownMonday <= $0 } ?? true)
            .accessibilityLabel("Previous week")

            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text("Week \(shownWeek)")
                    .font(.headline)
                Text(TrainingFormat.weekRange(shownMonday))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)

            Button { weekStart = shownMonday.adding(days: 7) } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(last.map { shownMonday >= $0 } ?? true)
            .accessibilityLabel("Next week")
        }
    }

    private func dayHeader(_ day: TrainingOptionDay) -> some View {
        HStack(spacing: 6) {
            Text(TrainingFormat.day(day.date))
            if day.current { TrainingChip(text: "Now", color: .accentColor) }
            if day.workDay { TrainingChip(text: "Work", color: .secondary, symbol: "briefcase.fill") }
            if day.restDay { TrainingChip(text: "Rest", color: .teal, symbol: "bed.double.fill") }
            if day.past && !day.current { TrainingChip(text: "Past", color: .secondary) }
            Spacer(minLength: 0)
        }
        .textCase(nil)
        .font(.subheadline.weight(.semibold))
    }

    private func dayRow(_ day: TrainingOptionDay) -> some View {
        Button { move(to: day) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon(day))
                    .font(.title3)
                    .foregroundStyle(iconColor(day))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title(day))
                        .font(.body.weight(day.current || !day.inPlan ? .regular : .semibold))
                        .foregroundStyle(day.current || !day.inPlan ? Color.secondary : Color.accentColor)
                    ForEach(day.sessions) { other in
                        Label {
                            Text("\(other.title)\(other.status.map { $0 == .planned || $0 == .unknown ? "" : " · " + TrainingFormat.statusLabel($0).lowercased() } ?? "")")
                        } icon: {
                            Image(systemName: TrainingFormat.symbol(other.kind))
                        }
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    }
                    ForEach(Array(day.events.enumerated()), id: \.offset) { _, event in
                        TrainingEventLine(event: event)
                    }
                    if !day.current {
                        ForEach(day.warnings, id: \.self) { warning in
                            Text(warning.message)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if day.fits {
                            Text("Fits your rules")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(day.current || !day.inPlan)
        .accessibilityIdentifier("training-move-\(day.weekday)")
    }

    private func swapRow(_ swap: TrainingSwapOption) -> some View {
        Button { swapping = swap } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.left.arrow.right")
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Swap with \(swap.session.title)")
                    if !swap.allowed {
                        Text(swap.session.status == .done ? "Done, so it stays." : "Outside the block.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if !swap.warnings.isEmpty {
                        Text(swap.warnings.count == 1 ? "1 warning" : "\(swap.warnings.count) warnings")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!swap.allowed)
        .accessibilityIdentifier("training-swap-\(swap.session.title)")
    }

    private func title(_ day: TrainingOptionDay) -> String {
        if day.current { return "It is on this day" }
        if !day.inPlan { return "Outside the block" }
        return "Move to \(day.weekday)"
    }

    private func icon(_ day: TrainingOptionDay) -> String {
        if day.current { return "pin.fill" }
        if !day.inPlan { return "minus.circle" }
        return day.fits ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private func iconColor(_ day: TrainingOptionDay) -> Color {
        if day.current || !day.inPlan { return .secondary }
        return day.fits ? .green : .orange
    }

    private func swapMessage(_ swap: TrainingSwapOption) -> String {
        let move = "\(session.title) goes to \(TrainingFormat.day(swap.session.date)), \(swap.session.title) to \(TrainingFormat.day(session.date))."
        guard !swap.warnings.isEmpty else { return move + " Both days fit your rules." }
        return move + "\n\n" + swap.warnings.map(\.message).joined(separator: "\n")
    }

    // MARK: - Actions

    private func load() async {
        do {
            options = try await store.options(for: session, weekStart: weekStart)
            error = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func move(to day: TrainingOptionDay) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await store.move(session, to: day.date)
                // Warnings for the new day ride along with the warning mark; they never undo the move.
                let text = TrainingFormat.moveMessage(result.session.title, to: result.session.date, warnings: result.warnings)
                onMoved(ToastMessage(text: text, isError: !result.warnings.isEmpty))
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    private func perform(_ swap: TrainingSwapOption) {
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await store.swap(session, with: swap.session.id)
                onMoved(ToastMessage(text: "\(session.title) and \(swap.session.title) swapped"))
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}
