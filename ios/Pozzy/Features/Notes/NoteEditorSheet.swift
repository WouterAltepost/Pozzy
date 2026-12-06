import SwiftUI

/// Create or edit a note: the title, the body as plain text with a Write / Preview switch for
/// the markdown, then the area, the pin and the tags. Unsaved changes ask before they are
/// thrown away.
struct NoteEditorSheet: View {
    private enum Pane: Hashable { case write, preview }
    private enum Field: Hashable { case title, body, tag }

    /// nil for a new note.
    let note: NoteItem?
    let knownTags: [String]
    let onSave: (NoteBody) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(AreasStore.self) private var areas
    @State private var title = ""
    @State private var text = ""
    @State private var areaId: String?
    @State private var tags: [String] = []
    @State private var pinned = false
    @State private var newTag = ""
    @State private var pane: Pane = .write
    @State private var busy = false
    @State private var confirmDiscard = false
    @State private var filled = false
    @FocusState private var focus: Field?

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var draft: NoteBody {
        NoteBody(title: trimmedTitle, body: text, areaId: areaId, tags: NoteFormat.cleanTags(tags + [newTag]), pinned: pinned)
    }

    private var hasChanges: Bool {
        guard filled else { return false }
        if let note {
            return trimmedTitle != note.title || text != note.body || areaId != note.areaId
                || draft.tags != note.tags || pinned != note.pinned
        }
        return !trimmedTitle.isEmpty || !text.isEmpty || !tags.isEmpty || areaId != nil || pinned
    }

    private var suggestions: [String] { knownTags.filter { !tags.contains($0) } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                        .font(.headline)
                        .focused($focus, equals: .title)
                        .submitLabel(.next)
                        .onSubmit { focus = .body }
                }

                Section {
                    Picker("Mode", selection: $pane) {
                        Text("Write").tag(Pane.write)
                        Text("Preview").tag(Pane.preview)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                .listSectionSpacing(.compact)

                Section {
                    switch pane {
                    case .write:
                        TextEditor(text: $text)
                            .focused($focus, equals: .body)
                            .frame(minHeight: 220)
                            .overlay(alignment: .topLeading) {
                                if text.isEmpty {
                                    Text("Write in markdown")
                                        .foregroundStyle(.tertiary)
                                        .padding(.top, 8)
                                        .padding(.leading, 5)
                                        .allowsHitTesting(false)
                                }
                            }
                            .accessibilityLabel("Body")
                    case .preview:
                        NoteMarkdownView(text: text)
                            .padding(.vertical, 6)
                    }
                } footer: {
                    Text(verbatim: "Markdown: # heading, - list, **bold**, *italic*, `code`, [link](https://…)")
                }

                Section("Details") {
                    Picker("Area", selection: $areaId) {
                        Text("None").tag(String?.none)
                        ForEach(areas.areas) { area in
                            Text(area.name).tag(String?.some(area.id))
                        }
                    }
                    Toggle("Pinned", isOn: $pinned)
                }

                Section {
                    ForEach(tags, id: \.self) { tag in
                        Text("#\(tag)")
                    }
                    .onDelete { tags.remove(atOffsets: $0) }
                    HStack {
                        TextField("Add a tag", text: $newTag)
                            .focused($focus, equals: .tag)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(addTag)
                        if !suggestions.isEmpty {
                            Menu {
                                ForEach(suggestions, id: \.self) { tag in
                                    Button("#\(tag)") { tags = NoteFormat.cleanTags(tags + [tag]) }
                                }
                            } label: {
                                Image(systemName: "tag")
                            }
                            .accessibilityLabel("Add an existing tag")
                        }
                    }
                } header: {
                    Text("Tags")
                } footer: {
                    if !tags.isEmpty { Text("Swipe a tag to remove it.") }
                }
            }
            .navigationTitle(note == nil ? "New note" : "Edit note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        if hasChanges { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) { save() }
                        .disabled(busy || trimmedTitle.isEmpty)
                }
            }
            .disabled(busy)
            .interactiveDismissDisabled(hasChanges)
            .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        .onAppear(perform: fill)
    }

    private func fill() {
        guard !filled else { return }
        if let note {
            title = note.title
            text = note.body
            areaId = note.areaId
            tags = note.tags
            pinned = note.pinned
        } else {
            focus = .title
        }
        filled = true
    }

    private func addTag() {
        tags = NoteFormat.cleanTags(tags + [newTag])
        newTag = ""
        focus = .tag
    }

    private func save() {
        let body = draft
        busy = true
        Task {
            let ok = await onSave(body)
            busy = false
            if ok { dismiss() }
        }
    }
}
