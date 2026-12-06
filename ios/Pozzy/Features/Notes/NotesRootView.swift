import SwiftUI

/// Notes behind the More tab.
struct NotesRootView: View {
    var body: some View {
        StoreHost(NotesStore.init) { store in
            NotesListView(store: store)
        }
        .navigationTitle("Notes")
    }
}

/// Pinned notes, then the rest, newest first. Search in the bar, area and tag in the filter
/// menu, + for a new note. Swipe right pins, swipe left deletes after a confirmation.
struct NotesListView: View {
    @Bindable var store: NotesStore

    @Environment(AreasStore.self) private var areas
    @State private var creating = false
    @State private var editingNote: NoteItem?
    @State private var deleting: NoteItem?
    @State private var toast: ToastMessage?
    @State private var commitTrigger = 0

    var body: some View {
        content
            .navigationTitle("Notes")
            .searchable(text: $store.filters.search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .onSubmit(of: .search) { Task { await store.load() } }
            .onChange(of: store.filters) { old, new in
                if old.search != new.search {
                    store.searchChanged()
                } else {
                    Task { await store.load() }
                }
            }
            .toolbar { toolbar }
            .sheet(isPresented: $creating) {
                NoteEditorSheet(note: nil, knownTags: store.knownTags) { body in
                    await create(body)
                }
            }
            .sheet(item: $editingNote) { note in
                NoteEditorSheet(note: note, knownTags: store.knownTags) { body in
                    await update(note, body)
                }
            }
            .navigationDestination(for: NoteRoute.self) { route in
                NoteDetailView(store: store, id: route.id) { note in
                    toast = ToastMessage(text: "“\(note.title)” deleted")
                }
            }
            .toast($toast)
            .sensoryFeedback(.success, trigger: commitTrigger)
            .task {
                if !store.hasLoaded { await store.load() }
            }
    }

    /// The count under the list, as Notes shows it.
    private var countText: String {
        "\(store.notes.count) \(store.notes.count == 1 ? "note" : "notes")"
    }

    /// On iOS 26 a confirmation is a popover pointing at the view it hangs on, so each row
    /// carries its own and the question points at the note being deleted.
    private func deletingBinding(_ note: NoteItem) -> Binding<Bool> {
        Binding(get: { deleting?.id == note.id }, set: { if !$0 { deleting = nil } })
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load notes", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private var list: some View {
        List {
            if store.filters.activeCount > 0 {
                Section {
                    HStack {
                        Text(filterSummary)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Clear") { clearFilters() }
                            .buttonStyle(.borderless)
                    }
                    .font(.subheadline)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
                .listSectionSpacing(.compact)
            }

            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if store.notes.isEmpty {
                Section { emptyState }
            }
            if !store.pinned.isEmpty {
                Section("Pinned") {
                    ForEach(store.pinned) { note in row(note) }
                }
            }
            if !store.unpinned.isEmpty {
                Section {
                    ForEach(store.unpinned) { note in row(note) }
                } header: {
                    if !store.pinned.isEmpty { Text("Notes") }
                }
            }
            if !store.notes.isEmpty {
                Section {
                } footer: {
                    Text(countText)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    private func row(_ note: NoteItem) -> some View {
        NavigationLink(value: NoteRoute(id: note.id)) {
            NoteRow(note: note)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { togglePin(note) } label: {
                Label(note.pinned ? "Unpin" : "Pin", systemImage: note.pinned ? "pin.slash" : "pin")
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // Not a destructive role: that would animate the row away before the confirmation.
            Button { deleting = note } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
        }
        .contextMenu {
            Button { togglePin(note) } label: {
                Label(note.pinned ? "Unpin" : "Pin", systemImage: note.pinned ? "pin.slash" : "pin")
            }
            Button { editingNote = note } label: {
                Label("Edit", systemImage: "square.and.pencil")
            }
            Button(role: .destructive) { deleting = note } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .confirmationDialog("Delete this note?", isPresented: deletingBinding(note), titleVisibility: .visible) {
            Button("Delete note", role: .destructive) { delete(note) }
        } message: {
            Text("“\(note.title)” is removed for good.")
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        let search = store.filters.search.trimmingCharacters(in: .whitespaces)
        if !search.isEmpty {
            ContentUnavailableView.search(text: search)
        } else if store.filters.activeCount > 0 {
            ContentUnavailableView {
                Label("No notes match", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No note has this area or tag.")
            } actions: {
                Button("Clear filters") { clearFilters() }
            }
        } else {
            ContentUnavailableView {
                Label("No notes", systemImage: "note.text")
            } description: {
                Text("Deliberately minimal: a title, markdown, an area and tags.")
            } actions: {
                Button("New note") { creating = true }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var filterSummary: String {
        var parts: [String] = []
        if let area = areas.area(store.filters.areaId) { parts.append(area.name) }
        if let tag = store.filters.tag { parts.append("#\(tag)") }
        return parts.joined(separator: " · ")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Picker("Area", selection: $store.filters.areaId) {
                    Text("All areas").tag(String?.none)
                    ForEach(areas.areas) { area in
                        Text(area.name).tag(String?.some(area.id))
                    }
                }
                .pickerStyle(.menu)
                Picker("Tag", selection: $store.filters.tag) {
                    Text("All tags").tag(String?.none)
                    ForEach(store.knownTags, id: \.self) { tag in
                        Text("#\(tag)").tag(String?.some(tag))
                    }
                }
                .pickerStyle(.menu)
                if store.filters.activeCount > 0 {
                    Button("Clear filters", role: .destructive) { clearFilters() }
                }
            } label: {
                Image(systemName: store.filters.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel(store.filters.activeCount > 0 ? "Filters, \(store.filters.activeCount) on" : "Filters")

            Button { creating = true } label: {
                Image(systemName: "square.and.pencil")
            }
            .accessibilityLabel("New note")
        }
    }

    // MARK: - Actions

    private func clearFilters() {
        store.filters.areaId = nil
        store.filters.tag = nil
    }

    private func create(_ body: NoteBody) async -> Bool {
        do {
            _ = try await store.create(body)
            commitTrigger += 1
            return true
        } catch {
            show(error)
            return false
        }
    }

    private func update(_ note: NoteItem, _ body: NoteBody) async -> Bool {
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
                _ = try await store.setPinned(note, !note.pinned)
                commitTrigger += 1
            } catch {
                show(error)
            }
        }
    }

    private func delete(_ note: NoteItem) {
        deleting = nil
        Task {
            do {
                try await store.delete(note)
                commitTrigger += 1
                toast = ToastMessage(text: "“\(note.title)” deleted")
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
