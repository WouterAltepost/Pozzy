import SwiftUI

/// The lightning sheet: write one line, Pozzy proposes what it is, adjust, confirm. Present it
/// from anywhere signed in:
///
///     .sheet(isPresented: $capturing) { CaptureComposerSheet() }
///
/// The text is stored before the proposal is asked for, so it lands in the Capture inbox even
/// when the proposal fails or the sheet is closed half way.
struct CaptureComposerSheet: View {
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        NavigationStack {
            StoreHost(CaptureStore.init) { store in
                CaptureComposerFlow(store: store, detent: $detent)
            }
            .navigationTitle("Capture")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large], selection: $detent)
    }
}

struct CaptureComposerFlow: View {
    let store: CaptureStore
    @Binding var detent: PresentationDetent

    private enum Step: Equatable {
        case compose
        case review(String)
        case created(String)
    }

    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .compose
    @State private var text = ""
    @State private var busy = false
    @State private var notice: String?
    @FocusState private var focused: Bool

    var body: some View {
        content
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .compose ? "Cancel" : "Close", role: .cancel) { dismiss() }
                }
                if step == .compose {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Capture", role: .confirm) { submit() }
                            .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .compose:
            compose
        case .review(let id):
            VStack(spacing: 0) {
                if let notice {
                    Label(notice, systemImage: "tray.and.arrow.down")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                }
                CaptureReviewForm(store: store, captureID: id) { result in
                    // Stays large: a medium sheet is see-through and the list behind muddles the message.
                    step = .created(CaptureFormat.created(result))
                } onDiscarded: { _ in
                    restart()
                }
            }
        case .created(let message):
            ContentUnavailableView {
                Label(message, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } description: {
                Text("Find it in its module. Nothing else was created.")
            } actions: {
                Button("Capture another") { restart() }
                    .buttonStyle(.borderedProminent)
                Button("Done") { dismiss() }
            }
        }
    }

    private var compose: some View {
        Form {
            Section {
                TextField("Anything: call dentist tomorrow", text: $text, axis: .vertical)
                    .lineLimit(3...10)
                    .focused($focused)
                    .disabled(busy)
                    .accessibilityLabel("Capture text")
                if busy {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Working out what it is").foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Stored first, then Pozzy proposes what it is: a task, event, goal, note or habit check-in. Nothing is created until you confirm. Try “note: …”, “goal: run 3x next week”, “event: standup tue 09:00” or “Water 1.5”.")
            }
            if let notice {
                Section {
                    Label(notice, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .onAppear { focused = true }
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !busy else { return }
        busy = true
        notice = nil
        Task {
            defer { busy = false }
            do {
                let (capture, proposalError) = try await store.submit(trimmed)
                text = ""
                if proposalError != nil || capture.proposal == nil {
                    notice = "Saved to the Capture inbox. No proposal came back, so pick the type yourself or try again."
                }
                step = .review(capture.id)
                detent = .large
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    private func restart() {
        notice = nil
        text = ""
        step = .compose
        detent = .medium
        focused = true
    }
}
