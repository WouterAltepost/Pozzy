import Foundation
import Observation

/// The notes list with its filters, and every write. Writes patch the list from the server's
/// answer and keep the API's order: pinned first, then the most recently changed.
@Observable
final class NotesStore {
    private(set) var notes: [NoteItem] = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    /// Every tag seen this session, for the tag filter and the editor's suggestions. Kept
    /// across loads so filtering by one tag does not hide the others.
    private(set) var knownTags: [String] = []
    var errorMessage: String?
    var filters = NoteFilters()

    @ObservationIgnored private let api: API
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(api: API) { self.api = api }

    var pinned: [NoteItem] { notes.filter(\.pinned) }
    var unpinned: [NoteItem] { notes.filter { !$0.pinned } }

    func note(id: String) -> NoteItem? { notes.first { $0.id == id } }

    // MARK: - Loading

    func load() async {
        generation += 1
        let current = generation
        isLoading = true
        defer { if current == generation { isLoading = false } }
        do {
            let loaded: [NoteItem] = try await api.get("/api/notes", query: filters.query)
            guard current == generation else { return }
            notes = loaded
            remember(loaded.flatMap(\.tags))
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            guard current == generation else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Typing in the search field: load once the typing pauses.
    func searchChanged() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    // MARK: - Writes

    func create(_ body: NoteBody) async throws -> NoteItem {
        let note: NoteItem = try await api.send(.post, "/api/notes", body: body)
        put(note)
        return note
    }

    func update(_ note: NoteItem, with body: NoteBody) async throws -> NoteItem {
        let updated: NoteItem = try await api.send(.patch, "/api/notes/\(note.id)", body: body)
        put(updated)
        return updated
    }

    func setPinned(_ note: NoteItem, _ pinned: Bool) async throws -> NoteItem {
        let updated: NoteItem = try await api.send(.patch, "/api/notes/\(note.id)", body: NotePinBody(pinned: pinned))
        put(updated)
        return updated
    }

    func delete(_ note: NoteItem) async throws {
        let _: Ignored = try await api.send(.delete, "/api/notes/\(note.id)")
        notes.removeAll { $0.id == note.id }
    }

    // MARK: - Private

    private func put(_ note: NoteItem) {
        notes.removeAll { $0.id == note.id }
        notes.append(note)
        notes.sort { a, b in
            if a.pinned != b.pinned { return a.pinned }
            return (a.updatedAt ?? .distantPast) > (b.updatedAt ?? .distantPast)
        }
        remember(note.tags)
    }

    private func remember(_ tags: [String]) {
        let merged = Set(knownTags).union(tags)
        if merged.count != knownTags.count {
            knownTags = merged.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
    }
}
