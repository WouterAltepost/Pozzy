import Foundation
import Observation

/// Today's and tomorrow's three do's, and the weekly goals of the week on screen. Writes patch
/// the one item the API sends back.
@Observable
final class GoalsStore {
    private(set) var today: Day
    /// Monday of the week whose goals are shown.
    private(set) var weekStart: Day
    private(set) var goals: [GoalsWeeklyGoal] = []
    private(set) var dos: [GoalsDailyDo] = []
    private(set) var suggestions: [Day: GoalsDoSuggestions] = [:]
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var isLoadingWeek = false
    var errorMessage: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
        let now = Day.today()
        today = now
        weekStart = now.monday
    }

    var tomorrow: Day { today.adding(days: 1) }
    var currentWeek: Day { today.monday }
    var isCurrentWeek: Bool { weekStart == currentWeek }

    func dos(on day: Day) -> [GoalsDailyDo] {
        dos.filter { $0.date == day }.sorted { ($0.position, $0.id) < ($1.position, $1.id) }
    }

    func goal(id: String) -> GoalsWeeklyGoal? { goals.first { $0.id == id } }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        let now = Day.today()
        if now != today {
            // A new day: the week on screen follows if it was the current one.
            if weekStart == today.monday { weekStart = now.monday }
            today = now
            suggestions = [:]
        }
        do {
            async let week: GoalsWeek = api.get("/api/goals", query: ["week_start": weekStart.iso])
            async let days: [GoalsDailyDo] = api.get("/api/dos", query: ["from": today.iso, "to": tomorrow.iso])
            let (loadedWeek, loadedDos) = try await (week, days)
            weekStart = loadedWeek.weekStart
            goals = loadedWeek.goals
            dos = loadedDos
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func showWeek(_ start: Day) async throws {
        let previous = weekStart
        weekStart = start.monday
        isLoadingWeek = true
        defer { isLoadingWeek = false }
        do {
            let week: GoalsWeek = try await api.get("/api/goals", query: ["week_start": weekStart.iso])
            guard week.weekStart == weekStart else { return }
            goals = week.goals
        } catch {
            weekStart = previous
            throw error
        }
    }

    // MARK: - Do's

    @discardableResult
    func createDo(on day: Day, title: String, taskId: String? = nil) async throws -> GoalsDailyDo {
        let created: GoalsDailyDo = try await api.send(.post, "/api/dos", body: GoalsDoCreateBody(date: day.iso, title: title, taskId: taskId))
        applyDo(created)
        return created
    }

    func renameDo(_ item: GoalsDailyDo, to title: String) async throws {
        let updated: GoalsDailyDo = try await api.send(.patch, "/api/dos/\(item.id)", body: GoalsDoTitleBody(title: title))
        applyDo(updated)
    }

    /// Ticks at once; the API also completes or reopens a linked task.
    func toggleDo(_ item: GoalsDailyDo) async throws -> GoalsDailyDo {
        setDo(item.id) { $0.done.toggle() }
        do {
            let updated: GoalsDailyDo = try await api.send(.patch, "/api/dos/\(item.id)", body: GoalsDoneBody(done: !item.done))
            applyDo(updated)
            return updated
        } catch {
            applyDo(item)
            throw error
        }
    }

    func deleteDo(_ item: GoalsDailyDo) async throws {
        let _: Ignored = try await api.send(.delete, "/api/dos/\(item.id)")
        dos.removeAll { $0.id == item.id }
    }

    /// Undo of a delete: the same title, day, link, state and place (rollover history is lost).
    func restoreDo(_ item: GoalsDailyDo) async throws {
        let body = GoalsDoCreateBody(date: item.date.iso, title: item.title, taskId: item.taskId, done: item.done, position: item.position)
        let created: GoalsDailyDo = try await api.send(.post, "/api/dos", body: body)
        applyDo(created)
    }

    func suggest(for day: Day) async throws {
        let result: GoalsDoSuggestions = try await api.send(.post, "/api/dos/suggest", body: GoalsSuggestBody(date: day.iso))
        suggestions[day] = result
    }

    func hideSuggestions(for day: Day) {
        suggestions[day] = nil
    }

    func accept(_ suggestion: GoalsDoSuggestion, for day: Day) async throws {
        try await createDo(on: day, title: suggestion.title, taskId: suggestion.taskId)
        suggestions[day]?.suggestions.removeAll { $0.id == suggestion.id }
    }

    /// The nightly rollover, run now (idempotent on the server).
    func rollover() async throws -> String {
        let result: GoalsRollover = try await api.send(.post, "/api/dos/rollover", body: GoalsEmptyBody())
        await load()
        return result.message
    }

    // MARK: - Weekly goals

    func createGoal(_ body: GoalsGoalBody) async throws -> GoalsWeeklyGoal {
        var body = body
        body.weekStart = weekStart
        let created: GoalsWeeklyGoal = try await api.send(.post, "/api/goals", body: body)
        applyGoal(created)
        return created
    }

    func updateGoal(_ id: String, _ body: GoalsGoalBody) async throws -> GoalsWeeklyGoal {
        let updated: GoalsWeeklyGoal = try await api.send(.patch, "/api/goals/\(id)", body: body)
        applyGoal(updated)
        return updated
    }

    func toggleGoal(_ goal: GoalsWeeklyGoal) async throws -> GoalsWeeklyGoal {
        setGoal(goal.id) { $0.done.toggle() }
        do {
            let updated: GoalsWeeklyGoal = try await api.send(.patch, "/api/goals/\(goal.id)", body: GoalsDoneBody(done: !goal.done))
            applyGoal(updated)
            return updated
        } catch {
            applyGoal(goal)
            throw error
        }
    }

    func step(_ goal: GoalsWeeklyGoal, by delta: Double) async throws -> GoalsWeeklyGoal {
        let updated: GoalsWeeklyGoal = try await api.send(.post, "/api/goals/\(goal.id)/progress", body: GoalsProgressBody(delta: delta))
        applyGoal(updated)
        return updated
    }

    func deleteGoal(_ goal: GoalsWeeklyGoal) async throws {
        let _: Ignored = try await api.send(.delete, "/api/goals/\(goal.id)")
        goals.removeAll { $0.id == goal.id }
    }

    // MARK: - Private

    private func applyDo(_ item: GoalsDailyDo) {
        if let index = dos.firstIndex(where: { $0.id == item.id }) {
            dos[index] = item
        } else {
            dos.append(item)
        }
    }

    private func setDo(_ id: String, _ change: (inout GoalsDailyDo) -> Void) {
        guard let index = dos.firstIndex(where: { $0.id == id }) else { return }
        change(&dos[index])
    }

    private func applyGoal(_ goal: GoalsWeeklyGoal) {
        if let index = goals.firstIndex(where: { $0.id == goal.id }) {
            if goal.weekStart == weekStart {
                goals[index] = goal
            } else {
                goals.remove(at: index)
            }
        } else if goal.weekStart == weekStart {
            goals.append(goal)
        }
    }

    private func setGoal(_ id: String, _ change: (inout GoalsWeeklyGoal) -> Void) {
        guard let index = goals.firstIndex(where: { $0.id == id }) else { return }
        change(&goals[index])
    }
}
