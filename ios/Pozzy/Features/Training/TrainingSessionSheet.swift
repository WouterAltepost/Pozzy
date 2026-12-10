import SwiftUI

/// One session: what it is, where it stands, the knee hint, and what to do with it. A run is
/// logged here (or ticked without one); a lift or physio is ticked, skipped with a note, or
/// undone. Move opens the days it could go to. A run session that is not done lists the week's
/// extra runs (an imported run ahead of its session, say) to count for it. A finished action
/// closes the sheet and says so on the page underneath (`onDone`); a refusal from the API stays
/// here as a toast.
struct TrainingSessionSheet: View {
    let store: TrainingStore
    let initial: TrainingSession
    let onDone: (ToastMessage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var logging: TrainingRunTarget?
    @State private var skipping = false
    @State private var skipNote = ""
    @State private var deleting: TrainingRun?
    @State private var busy = false
    @State private var toast: ToastMessage?
    @State private var success = 0
    @State private var path: [TrainingMoveTarget] = []
    @State private var detent: PresentationDetent = .medium

    /// The live copy from the store, so a hold or a deleted run shows at once.
    private var session: TrainingSession { store.session(id: initial.id) ?? initial }
    private var isRun: Bool { session.kind == .run }
    private var isClosed: Bool { session.status == .done || session.status == .skipped }
    /// Runs of this week that count for no session, which this run session can take.
    private var extraRuns: [TrainingRun] {
        guard isRun, session.status != .done else { return [] }
        return store.extraRuns(inWeekOf: session.date)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    header
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
                }

                if let detail = session.detail, !detail.isEmpty {
                    Section {
                        Text(detail)
                        if let note = session.note, !note.isEmpty {
                            Text(note).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }

                ForEach(session.hints, id: \.self) { hint in
                    Section {
                        Label {
                            Text(hint.message)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                        if hint.isHold, let distance = hint.distanceM {
                            Button("Hold at \(TrainingFormat.km(distance))") { hold() }
                                .accessibilityIdentifier("training-hold")
                        }
                    } header: {
                        Text("Knee")
                    } footer: {
                        if !hint.isHold { Text("Pozzy suggests; you decide, and the physio has the last word.") }
                    }
                }

                if !extraRuns.isEmpty {
                    extraRunsSection
                }

                actions

                if !session.runs.isEmpty {
                    Section("Logged") {
                        ForEach(session.runs) { run in
                            TrainingRunRow(run: run, showsSession: false)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { deleting = run } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .contextMenu {
                                    Button(role: .destructive) { deleting = run } label: {
                                        Label("Delete run", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .navigationDestination(for: TrainingMoveTarget.self) { target in
                TrainingMoveView(store: store, session: target.session) { message in
                    finish(message)
                }
            }
            .disabled(busy)
            .toast($toast)
        }
        .presentationDetents([.medium, .large], selection: $detent)
        // A knee hint or an extra run sits above Log run: open tall enough to read both.
        .onAppear { if !initial.hints.isEmpty || !extraRuns.isEmpty { detent = .large } }
        // The move list is a week of days: give it the whole height.
        .onChange(of: path) { if !path.isEmpty { detent = .large } }
        .sensoryFeedback(.success, trigger: success)
        .sheet(item: $logging) { target in
            TrainingRunLogSheet(target: target) { run in
                Task { await store.refresh() }
                finish(.long(TrainingFormat.loggedMessage(run), isError: !run.ruleWarnings.isEmpty))
            }
        }
        .alert("Skip \(session.title)?", isPresented: $skipping) {
            TextField("Note, optional", text: $skipNote)
            Button("Skip") { setStatus("skipped", note: skipNote) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A skip is an excused day: no streak break. Add why, if you like (for example: Hungover).")
        }
        .confirmationDialog(
            "Delete this run?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible,
            presenting: deleting
        ) { run in
            Button("Delete run", role: .destructive) { delete(run) }
        } message: { _ in
            Text("The habit's tick for that day goes too when no other run is left.")
        }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            TrainingKindTile(kind: session.kind, done: session.status == .done, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(TrainingFormat.day(session.date) + (session.targetDistanceM.map { " · " + TrainingFormat.km($0) } ?? ""))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    TrainingChip(text: TrainingFormat.statusLabel(session.status), color: session.status.trainingColor,
                                 symbol: TrainingFormat.statusSymbol(session.status))
                    if let moved = TrainingFormat.movedFrom(session) {
                        TrainingChip(text: moved, color: .secondary, symbol: "arrow.uturn.right")
                    }
                }
                if session.status == .skipped, let note = session.entryNote, !note.isEmpty {
                    Text("Skipped: \(note)").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var extraRunsSection: some View {
        Section {
            ForEach(extraRuns) { run in
                VStack(alignment: .leading, spacing: 8) {
                    TrainingRunRow(run: run)
                    Button { attach(run) } label: {
                        Label("Count for this session", systemImage: "link")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("training-attach-\(HabitFormat.weekdays[run.date.weekdayIndex])")
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("Extra runs this week")
        } footer: {
            Text("Counting a run here moves \(session.title) to that run's day.")
        }
    }

    @ViewBuilder
    private var actions: some View {
        if isRun && session.status == .done {
            // Done already: a second run is rare, so it is a plain row instead of the big button.
            Section {
                Button { startLogging() } label: {
                    Label("Log another run", systemImage: "figure.run")
                }
                .accessibilityIdentifier("training-log-run")
            }
        } else if isRun {
            Section {
                Button { startLogging() } label: {
                    Label("Log run", systemImage: "figure.run")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(AppModule.training.color)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("training-log-run")
            }
        }

        Section {
            if !isClosed {
                Button { setStatus("done") } label: {
                    Label(isRun ? "Done without a run" : "Mark done", systemImage: "checkmark.circle")
                }
                Button { skipNote = ""; skipping = true } label: {
                    Label("Skip", systemImage: "forward.end")
                }
                .tint(.orange)
            } else {
                Button { setStatus("open") } label: {
                    Label(session.status == .done ? "Undo done" : "Undo skip", systemImage: "arrow.uturn.backward")
                }
            }
            NavigationLink(value: TrainingMoveTarget(session: session)) {
                Label("Move to another day", systemImage: "calendar.badge.clock")
            }
            .accessibilityIdentifier("training-move")
        } footer: {
            if isRun && !session.runs.isEmpty && isClosed {
                Text("A run is logged. Delete it below to reopen the session.")
            }
        }
    }

    // MARK: - Actions

    private func startLogging() {
        logging = TrainingRunTarget(sessionID: session.id, title: session.title, date: session.date, targetDistanceM: session.targetDistanceM)
    }

    private func setStatus(_ status: String, note: String? = nil) {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let current = session
        run {
            let updated = try await store.setStatus(current, status, note: trimmed?.isEmpty == false ? trimmed : nil)
            let message: String
            switch status {
            case "done": message = "\(updated.title) done"
            case "skipped": message = "\(updated.title) skipped"
            default: message = "\(updated.title) reopened"
            }
            // Undo puts it back to open; reopening itself has nothing to undo.
            let undo: (() -> Void)? = status == "open" ? nil : {
                Task { try? await store.setStatus(updated, "open") }
            }
            finish(ToastMessage(text: message, undo: undo))
        }
    }

    private func hold() {
        let current = session
        run {
            let updated = try await store.hold(current)
            toast = ToastMessage(text: "\(updated.title) held at \(TrainingFormat.km(updated.targetDistanceM))")
            success += 1
        }
    }

    private func attach(_ extra: TrainingRun) {
        let current = session
        run {
            let result = try await store.attach(extra, to: current)
            finish(.long(TrainingFormat.attachMessage(result.run, session: result.session), isError: !result.run.ruleWarnings.isEmpty))
        }
    }

    private func delete(_ runToDelete: TrainingRun) {
        run {
            try await store.deleteRun(runToDelete)
            toast = ToastMessage(text: "Run deleted")
        }
    }

    private func finish(_ message: ToastMessage) {
        success += 1
        onDone(message)
        dismiss()
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}

/// Pushes the move list inside the session sheet.
struct TrainingMoveTarget: Hashable {
    let session: TrainingSession
}
