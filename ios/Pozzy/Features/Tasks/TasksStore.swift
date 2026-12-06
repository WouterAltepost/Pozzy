import Foundation
import Observation

/// The task list and every write to a task. Writes patch the one task the API sends back
/// instead of reloading the list. Area, search and "show completed" filter on the server, the
/// All / Urgent / Important focus filters the loaded list, as on the web app.
@Observable
final class TasksStore {
    enum Focus: String, CaseIterable, Identifiable {
        case all, urgent, important

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    private(set) var items: [TaskItem] = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    /// Tasks just completed stay on screen for a moment, in place, before they leave the list.
    private(set) var lingering: Set<String> = []
    var errorMessage: String?

    var focus: Focus = .all
    var areaFilter: String?
    var includeClosed = false
    var query = ""

    @ObservationIgnored private let api: API
    @ObservationIgnored private var generation = 0

    init(api: API) {
        self.api = api
    }

    var visible: [TaskItem] {
        items.filter { task in
            guard includeClosed || !task.isClosed || lingering.contains(task.id) else { return false }
            switch focus {
            case .all: return true
            case .urgent: return task.urgent
            case .important: return task.important
            }
        }
    }

    var openCount: Int { items.filter { !$0.isClosed }.count }

    var isFiltered: Bool { focus != .all || areaFilter != nil || !query.trimmingCharacters(in: .whitespaces).isEmpty }

    func task(id: String) -> TaskItem? { items.first { $0.id == id } }

    // MARK: - Loading

    func load() async {
        generation += 1
        let mine = generation
        isLoading = true
        defer { if mine == generation { isLoading = false } }
        var params: [String: String] = [:]
        if includeClosed { params["include_closed"] = "1" }
        if let areaFilter { params["area_id"] = areaFilter }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { params["q"] = q }
        do {
            let loaded: [TaskItem] = try await api.get("/api/tasks", query: params)
            // A slower, older request (typing in search) must not overwrite a newer one.
            guard mine == generation else { return }
            items = loaded
            lingering = []
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            if mine == generation { errorMessage = error.localizedDescription }
        }
    }

    // MARK: - Writes

    func create(_ body: TasksBody) async throws -> TaskItem {
        let task: TaskItem = try await api.send(.post, "/api/tasks", body: body)
        apply(task)
        return task
    }

    func update(_ id: String, _ body: TasksBody) async throws -> TaskItem {
        let task: TaskItem = try await api.send(.patch, "/api/tasks/\(id)", body: body)
        apply(task)
        return task
    }

    /// Ticks at once, then completes on the server (which logs the minutes in Hours: the given
    /// ones, else the estimate). The task lingers until `endLinger` so the tick can be seen.
    func complete(_ task: TaskItem, minutes: Int? = nil) async throws -> TaskItem {
        let previous = task
        setLocal(task.id) { $0.status = .done }
        lingering.insert(task.id)
        do {
            let done: TaskItem = try await api.send(.post, "/api/tasks/\(task.id)/complete", body: TasksCompleteBody(actualMinutes: minutes))
            replaceLocal(done)
            return done
        } catch {
            lingering.remove(task.id)
            replaceLocal(previous)
            throw error
        }
    }

    func endLinger(_ id: String) {
        lingering.remove(id)
    }

    /// Reopen a done task, or Undo a completion: back to the status it had.
    func setStatus(_ task: TaskItem, _ status: TaskItemStatus) async throws -> TaskItem {
        lingering.remove(task.id)
        let updated: TaskItem = try await api.send(.patch, "/api/tasks/\(task.id)", body: TasksStatusBody(status: status.rawValue))
        apply(updated)
        return updated
    }

    func move(_ task: TaskItem, to quadrant: TaskQuadrant) async throws -> TaskItem {
        let moved: TaskItem = try await api.send(.post, "/api/tasks/\(task.id)/move", body: TasksMoveBody(quadrant: quadrant.rawValue))
        apply(moved)
        return moved
    }

    func delete(_ task: TaskItem) async throws {
        let _: Ignored = try await api.send(.delete, "/api/tasks/\(task.id)")
        items.removeAll { $0.id == task.id }
        lingering.remove(task.id)
    }

    // MARK: - Scheduling

    /// Free slots come from the API (deterministic, Claude may rank them). Works without AI.
    func suggestSlots(for id: String, durationMinutes: Int? = nil) async throws -> TasksSlotSuggestion {
        try await api.send(.post, "/api/tasks/\(id)/suggest-slot", body: TasksSuggestBody(durationMinutes: durationMinutes))
    }

    func schedule(_ id: String, start: Date, end: Date?) async throws -> TaskItem {
        let task: TaskItem = try await api.send(.post, "/api/tasks/\(id)/schedule", body: TasksScheduleBody(start: start, end: end))
        apply(task)
        return task
    }

    func unschedule(_ id: String) async throws -> TaskItem {
        let task: TaskItem = try await api.send(.post, "/api/tasks/\(id)/unschedule", body: TasksEmptyBody())
        apply(task)
        return task
    }

    // MARK: - Private

    /// Put the server's version in place; a closed task leaves the list unless completed ones show.
    private func apply(_ task: TaskItem) {
        if task.isClosed && !includeClosed && !lingering.contains(task.id) {
            items.removeAll { $0.id == task.id }
            return
        }
        if let index = items.firstIndex(where: { $0.id == task.id }) {
            items[index] = task
        } else {
            items.insert(task, at: 0)
        }
    }

    private func replaceLocal(_ task: TaskItem) {
        if let index = items.firstIndex(where: { $0.id == task.id }) {
            items[index] = task
        } else {
            items.insert(task, at: 0)
        }
    }

    private func setLocal(_ id: String, _ change: (inout TaskItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }
}
