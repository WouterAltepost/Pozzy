import SwiftUI

/// A note to read: the title, when it changed, its area and tags, and the body rendered from
/// markdown. Edit opens the editor sheet; pin and delete sit next to it.
struct NoteDetailView: View {
    let store: NotesStore
    let id: String
    let onDeleted: (NoteItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AreasStore.self) private var areas
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var toast: ToastMessage?
    @State private var commitTrigger = 0
    /// The last copy seen, so the page does not flash "not found" while it closes after a delete.
    @State private var last: NoteItem?

    private var note: NoteItem? { store.note(id: id) ?? last }

    var body: some View {
        Group {
            if let note {
                page(note)
            } else {
                ContentUnavailableView("Note not found", systemImage: "note.text", description: Text("It may have been deleted."))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toast($toast)
        .sensoryFeedback(.success, trigger: commitTrigger)
        .onAppear { last = store.note(id: id) }
        .onChange(of: store.note(id: id)) { _, fresh in
            if let fresh { last = fresh }
        }
    }

    private func page(_ note: NoteItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(note.title)
                    .font(.title.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if note.pinned {
                            Label("Pinned", systemImage: "pin.fill")
                                .foregroundStyle(.orange)
                        }
                        Text(NoteFormat.edited(note.updatedAt))
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                    if note.areaId != nil || !note.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                if let area = areas.area(note.areaId) {
                                    AreaLabel(name: area.name, color: areas.color(area.id))
                                        .padding(.trailing, 4)
                                }
                                ForEach(note.tags, id: \.self) { tag in
                                    Text("#\(tag)")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(.fill.tertiary, in: .capsule)
                                }
                            }
                        }
                    }
                }

                Divider()

                if note.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("No additional text")
                        .foregroundStyle(.secondary)
                } else {
                    NoteMarkdownView(text: note.body)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { togglePin(note) } label: {
                    Image(systemName: note.pinned ? "pin.slash" : "pin")
                }
                .accessibilityLabel(note.pinned ? "Unpin" : "Pin")
                Button { confirmDelete = true } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Delete note")
                .confirmationDialog("Delete this note?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete note", role: .destructive) { delete(note) }
                } message: {
                    Text("“\(note.title)” is removed for good.")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }
            }
        }
        .sheet(isPresented: $editing) {
            NoteEditorSheet(note: note, knownTags: store.knownTags) { body in
                await save(note, body)
            }
        }
    }

    // MARK: - Actions

    private func save(_ note: NoteItem, _ body: NoteBody) async -> Bool {
        do {
            _ = try await store.update(note, with: body)
            commitTrigger += 1
            return true
        } catch {
            show(error)
            return false
        }
    }

    private func togglePin(_ note: NoteItem) {
        Task {
            do {
                let updated = try await store.setPinned(note, !note.pinned)
                commitTrigger += 1
                toast = ToastMessage(text: updated.pinned ? "Pinned" : "Unpinned")
            } catch {
                show(error)
            }
        }
    }

    private func delete(_ note: NoteItem) {
        Task {
            do {
                try await store.delete(note)
                dismiss()
                onDeleted(note)
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        if error is CancellationError || (error as? APIError) == .signedOut { return }
        toast = ToastMessage(text: error.localizedDescription, isError: true)
    }
}
