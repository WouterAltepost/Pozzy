import SwiftUI

/// Capture: a text field to dump anything into, the inbox of captures waiting for a decision,
/// and the handled ones. A row opens its proposal to adjust and confirm; swipe right confirms
/// as proposed (or asks for a proposal), swipe left discards.
struct CaptureRootView: View {
    var body: some View {
        StoreHost(CaptureStore.init) { store in
            CaptureScreen(store: store)
        }
        .navigationTitle("Capture")
    }
}

struct CaptureScreen: View {
    let store: CaptureStore

    @State private var text = ""
    @State private var submitting = false
    @State private var reviewing: CaptureReviewTarget?
    @State private var deleting: CaptureItem?
    @State private var showHandled = false
    @State private var working: Set<String> = []
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0
    @State private var successTrigger = 0
    @State private var composing = false
    @FocusState private var focused: Bool

    /// The lightning sheet is opened by the app shell; UI tests can open it from here in a
    /// debug build so the sheet is checked on its own.
    private var showsComposerButton: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["POZZY_UITEST_CAPTURE_COMPOSER"] == "1"
        #else
        false
        #endif
    }

    var body: some View {
        content
            .navigationTitle("Capture")
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .captureInboxChanged)) { note in
                // The lightning sheet has its own store; pick up what it captured.
                if (note.object as AnyObject?) !== store {
                    Task { await store.load() }
                }
            }
            .sheet(item: $reviewing) { target in
                CaptureReviewSheet(store: store, captureID: target.id) { message in
                    toast = message
                }
            }
            .confirmationDialog("Delete this capture?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { capture in
                Button("Delete capture", role: .destructive) { delete(capture) }
            } message: { capture in
                Text(capture.status == .processed ? "Whatever it created stays." : capture.rawText)
            }
            .toolbar {
                if showsComposerButton {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { composing = true } label: {
                            Label("Quick capture", systemImage: "bolt.fill")
                        }
                        .accessibilityLabel("Quick capture")
                    }
                }
            }
            .sheet(isPresented: $composing) { CaptureComposerSheet() }
            .toast($toast)
            .sensoryFeedback(.success, trigger: successTrigger)
            .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load captures", message: error) { await store.load() }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var list: some View {
        List {
            Section {
                TextField("Anything: call dentist tomorrow", text: $text, axis: .vertical)
                    .lineLimit(2...8)
                    .focused($focused)
                    .accessibilityLabel("Capture text")
                Button {
                    submit()
                } label: {
                    HStack {
                        Spacer()
                        if submitting { ProgressView().padding(.trailing, 4) }
                        Text("Capture").fontWeight(.semibold)
                        Spacer()
                    }
                }
                .disabled(submitting || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } footer: {
                Text("Stored first, then Pozzy proposes what it is. Nothing is created until you confirm. Try “note: …”, “goal: run 3x next week”, “event: standup tue 09:00” or a habit and a number.")
            }

            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }

            Section {
                if store.inbox.isEmpty {
                    ContentUnavailableView("Nothing waiting", systemImage: "bolt", description: Text("Captured items wait here until you confirm or discard them."))
                }
                ForEach(store.inbox) { capture in
                    inboxRow(capture)
                }
            } header: {
                HStack {
                    Text("Inbox")
                    Spacer()
                    Text("\(store.inbox.count)").monospacedDigit()
                }
            } footer: {
                if !store.inbox.isEmpty {
                    Text("Swipe right to confirm, left to discard. Tap to review.")
                }
            }

            if !store.handled.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showHandled) {
                        ForEach(store.handled) { capture in
                            handledRow(capture)
                        }
                    } label: {
                        Text("Handled · \(store.handled.count)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    // MARK: - Rows

    private func inboxRow(_ capture: CaptureItem) -> some View {
        Button {
            reviewing = CaptureReviewTarget(id: capture.id)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: capture.proposal?.type.symbol ?? "bolt.fill")
                    .font(.body)
                    .foregroundStyle(capture.proposal == nil ? Color.yellow : Color.accentColor)
                    .frame(width: 24)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(capture.rawText)
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        Text(CaptureFormat.proposalLine(capture))
                            .italic(capture.proposal == nil)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if working.contains(capture.id) {
                            ProgressView().controlSize(.mini)
                        } else {
                            Text(CaptureFormat.when(capture.createdAt))
                                .monospacedDigit()
                                .fixedSize()
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the proposal")
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if capture.proposal != nil {
                Button { confirmAsProposed(capture) } label: {
                    Label("Confirm", systemImage: "checkmark")
                }
                .tint(.green)
            } else {
                Button { propose(capture) } label: {
                    Label("Propose", systemImage: "wand.and.sparkles")
                }
                .tint(.blue)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { discard(capture) } label: {
                Label("Discard", systemImage: "xmark")
            }
            .tint(.red)
        }
        .contextMenu {
            if capture.proposal != nil {
                Button { confirmAsProposed(capture) } label: {
                    Label("Confirm as proposed", systemImage: "checkmark.circle")
                }
            } else {
                Button { propose(capture) } label: {
                    Label("Propose", systemImage: "wand.and.sparkles")
                }
            }
            Button { reviewing = CaptureReviewTarget(id: capture.id) } label: {
                Label("Review", systemImage: "square.and.pencil")
            }
            Button(role: .destructive) { discard(capture) } label: {
                Label("Discard", systemImage: "xmark")
            }
        }
    }

    private func handledRow(_ capture: CaptureItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(capture.rawText)
                .lineLimit(2)
            HStack(spacing: 6) {
                Text(CaptureFormat.outcome(capture))
                    .foregroundStyle(capture.status == .processed ? Color.green : Color.secondary)
                Spacer(minLength: 4)
                Text(CaptureFormat.when(capture.processedAt ?? capture.updatedAt))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { deleting = capture } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
        }
        .contextMenu {
            Button(role: .destructive) { deleting = capture } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Actions

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !submitting else { return }
        submitting = true
        Task {
            defer { submitting = false }
            do {
                let (capture, proposalError) = try await store.submit(trimmed)
                text = ""
                tapTrigger += 1
                if let proposalError {
                    toast = ToastMessage(text: "Captured. No proposal: \(proposalError)", isError: true)
                } else {
                    toast = ToastMessage(text: "Captured: \(CaptureFormat.proposalLine(capture))")
                }
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    private func propose(_ capture: CaptureItem) {
        work(capture) {
            let processed = try await store.process(capture.id)
            return ToastMessage(text: "Proposed: \(CaptureFormat.proposalLine(processed))")
        }
    }

    private func confirmAsProposed(_ capture: CaptureItem) {
        guard let proposal = capture.proposal else { return }
        let draft = CaptureDraft(proposal: proposal)
        if let problem = draft.problem {
            // Not confirmable as it stands: open it so the missing field can be filled in.
            toast = ToastMessage(text: problem, isError: true)
            reviewing = CaptureReviewTarget(id: capture.id)
            return
        }
        work(capture) {
            let result = try await store.confirm(capture.id, draft: draft)
            successTrigger += 1
            return ToastMessage(text: CaptureFormat.created(result))
        }
    }

    private func discard(_ capture: CaptureItem) {
        work(capture) {
            _ = try await store.discard(capture.id)
            return ToastMessage(text: "Discarded “\(capture.rawText)”")
        }
    }

    private func delete(_ capture: CaptureItem) {
        work(capture) {
            try await store.delete(capture.id)
            return ToastMessage(text: "Deleted")
        }
    }

    private func work(_ capture: CaptureItem, _ action: @escaping () async throws -> ToastMessage) {
        tapTrigger += 1
        working.insert(capture.id)
        Task {
            defer { working.remove(capture.id) }
            do {
                toast = try await action()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}

struct CaptureReviewTarget: Identifiable {
    let id: String
}
