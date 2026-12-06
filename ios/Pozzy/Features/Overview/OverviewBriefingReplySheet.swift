import SwiftUI

/// Reply to today's briefing: the thread so far, the changes Claude proposed in answer to the
/// last note (nothing happens until they are applied), and a field for a new note.
struct OverviewBriefingReplySheet: View {
    let store: OverviewStore

    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var ticked: Set<Int> = []
    @State private var sending = false
    @State private var applying = false
    @State private var error: String?
    @State private var toast: ToastMessage?
    @State private var successTrigger = 0

    private var briefing: OverviewBriefing? { store.briefing.value?.briefing }
    private var notes: [OverviewBriefingNote] { briefing?.notes ?? [] }
    private var pending: [OverviewBriefingAction] { notes.last?.actions.filter { !$0.applied } ?? [] }

    var body: some View {
        NavigationStack {
            Form {
                if notes.isEmpty {
                    Section {
                        Text("Tell Pozzy what changed: \"the deploy is fixed\", \"that email is not my concern\", \"I am off this week\". It rewrites the briefing and proposes changes to your data.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Thread") {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            VStack(alignment: .leading, spacing: 8) {
                                OverviewBubble(text: note.text, mine: true)
                                OverviewBubble(text: note.reply, mine: false)
                            }
                            .padding(.vertical, 4)
                            .listRowSeparator(.hidden)
                        }
                    }
                }

                if !pending.isEmpty {
                    Section {
                        ForEach(pending) { action in
                            Button {
                                if ticked.contains(action.index) { ticked.remove(action.index) } else { ticked.insert(action.index) }
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: ticked.contains(action.index) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(ticked.contains(action.index) ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(action.label)
                                            .foregroundStyle(.primary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        if let reason = action.reason, !reason.isEmpty {
                                            Text(reason)
                                                .font(.footnote)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(ticked.contains(action.index) ? .isSelected : [])
                        }
                        Button(ticked.isEmpty ? "Apply" : "Apply \(ticked.count)") { apply() }
                            .fontWeight(.semibold)
                            .disabled(ticked.isEmpty || applying)
                    } header: {
                        Text("Proposed changes")
                    } footer: {
                        Text("Nothing changes until you apply it.")
                    }
                }

                Section {
                    TextField("Add a note to today's briefing", text: $draft, axis: .vertical)
                        .lineLimit(3...8)
                        .disabled(sending)
                    Button {
                        send()
                    } label: {
                        if sending {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Sending")
                            }
                        } else {
                            Text("Send note")
                        }
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Reply to the briefing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .toast($toast)
        }
        .sensoryFeedback(.success, trigger: successTrigger)
        .onAppear(perform: tickAll)
    }

    /// Proposals start ticked, as on the web app: usually all of them are wanted.
    private func tickAll() {
        ticked = Set(pending.map(\.index))
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        error = nil
        Task {
            do {
                try await store.reply(text)
                draft = ""
                tickAll()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                self.error = error.localizedDescription
            }
            sending = false
        }
    }

    private func apply() {
        guard !notes.isEmpty else { return }
        let indexes = pending.map(\.index).filter { ticked.contains($0) }
        applying = true
        error = nil
        Task {
            do {
                let result = try await store.apply(actions: indexes, noteIndex: notes.count - 1)
                toast = ToastMessage(text: result.message, isError: !result.ok)
                if result.ok { successTrigger += 1 }
                tickAll()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                self.error = error.localizedDescription
            }
            applying = false
        }
    }
}

/// A message in the reply thread: Wouter's on the right in the tint, Pozzy's on the left in grey.
struct OverviewBubble: View {
    let text: String
    let mine: Bool

    var body: some View {
        HStack {
            if mine { Spacer(minLength: 40) }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(mine ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(mine ? Color.accentColor : Color(.secondarySystemFill), in: .rect(cornerRadius: 16, style: .continuous))
            if !mine { Spacer(minLength: 40) }
        }
        .accessibilityLabel(mine ? "You: \(text)" : "Pozzy: \(text)")
    }
}
