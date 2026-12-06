import SwiftUI

/// One capture under review: its text, then the proposal to adjust and Confirm, or Propose when
/// there is none yet, and Discard. Shared by the inbox's review sheet and the lightning sheet;
/// the parent owns the NavigationStack and the Cancel button, this adds Confirm.
struct CaptureReviewForm: View {
    let store: CaptureStore
    let captureID: String
    let onConfirmed: (CaptureConfirmResult) -> Void
    let onDiscarded: (CaptureItem) -> Void

    @State private var draft = CaptureDraft(proposal: nil)
    @State private var filledFrom: CaptureProposal?
    @State private var busy = false
    @State private var errorText: String?
    @State private var confirmTrigger = 0

    private var capture: CaptureItem? { store.capture(id: captureID) }

    var body: some View {
        Form {
            if let capture {
                Section {
                    Text(capture.rawText)
                        .font(.body)
                        .textSelection(.enabled)
                } header: {
                    Text("Captured \(CaptureFormat.when(capture.createdAt))")
                }

                if capture.proposal != nil {
                    CaptureProposalForm(draft: $draft, proposal: capture.proposal)
                } else {
                    Section {
                        Button {
                            propose()
                        } label: {
                            HStack {
                                Label("Propose what it is", systemImage: "wand.and.sparkles")
                                if busy {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(busy)
                    } footer: {
                        Text("No proposal yet. Pozzy asks Claude, or its own rules when AI is off.")
                    }
                }

                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                if capture.status == .new {
                    Section {
                        Button("Discard capture", role: .destructive) { discard() }
                            .frame(maxWidth: .infinity)
                            .disabled(busy)
                    }
                }
            } else {
                ContentUnavailableView("Capture not found", systemImage: "bolt.slash")
            }
        }
        .environment(\.timeZone, Calendar.pozzy.timeZone)
        .environment(\.calendar, Calendar.pozzy)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Confirm", role: .confirm) { confirm() }
                    .disabled(busy || capture?.proposal == nil || draft.problem != nil || capture?.status != .new)
            }
        }
        .onAppear(perform: refill)
        .onChange(of: capture?.proposal) { refill() }
        .sensoryFeedback(.success, trigger: confirmTrigger)
    }

    /// Fill the editor from the proposal once, and again when a proposal first arrives.
    private func refill() {
        guard let proposal = capture?.proposal, proposal != filledFrom else { return }
        filledFrom = proposal
        draft = CaptureDraft(proposal: proposal)
    }

    private func propose() {
        run {
            _ = try await store.process(captureID)
        }
    }

    private func confirm() {
        guard draft.problem == nil else { return }
        let draft = self.draft
        run {
            let result = try await store.confirm(captureID, draft: draft)
            confirmTrigger += 1
            onConfirmed(result)
        }
    }

    private func discard() {
        run {
            let discarded = try await store.discard(captureID)
            onDiscarded(discarded)
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        errorText = nil
        Task {
            defer { busy = false }
            do {
                try await work()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}

/// The inbox's review sheet for one capture.
struct CaptureReviewSheet: View {
    let store: CaptureStore
    let captureID: String
    let onFinish: (ToastMessage) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CaptureReviewForm(store: store, captureID: captureID) { result in
                onFinish(ToastMessage(text: CaptureFormat.created(result)))
                dismiss()
            } onDiscarded: { _ in
                onFinish(ToastMessage(text: "Discarded"))
                dismiss()
            }
            .navigationTitle("Capture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
    }
}
