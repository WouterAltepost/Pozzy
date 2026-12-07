import Foundation
import Observation

/// The habit week grid for the Today screen, and every write to a day of a habit. Writes patch
/// the one row the API sends back instead of reloading the week.
@Observable
final class HabitsStore {
    /// What a write changed, so the screen can say it and offer Undo.
    struct Change: Identifiable {
        let id = UUID()
        let habitID: String
        let day: Day
        let previous: HabitDay?
        let message: String
    }

    private(set) var grid: WeekGrid?
    private(set) var selectedDay: Day
    private(set) var today: Day
    private(set) var isLoading = false
    /// The Habits tab can show archived habits too; Today never does.
    private(set) var includeInactive = false
    var errorMessage: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
        let now = Day.today()
        today = now
        selectedDay = now
    }

    var active: [Habit] { grid?.trackers.filter(\.active) ?? [] }
    var all: [Habit] { grid?.trackers ?? [] }
    var hasLoaded: Bool { grid != nil }

    func habit(id: String) -> Habit? { grid?.trackers.first { $0.id == id } }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            var query = ["week_start": selectedDay.monday.iso]
            if includeInactive { query["include_inactive"] = "1" }
            let week: WeekGrid = try await api.get("/api/trackers/week", query: query)
            grid = week
            today = week.today
            if selectedDay > today { selectedDay = today }
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Coming back to the app: jump to the new day after midnight, otherwise just refresh.
    func refreshOnForeground() async {
        guard hasLoaded else { return }
        let now = Day.today()
        if now != today {
            today = now
            selectedDay = now
        }
        await load()
    }

    func select(_ day: Day) async {
        let target = min(day, today)
        let needsWeek = target.monday != grid?.weekStart
        selectedDay = target
        if needsWeek { await load() }
    }

    func setIncludeInactive(_ value: Bool) async {
        includeInactive = value
        await load()
    }

    /// Step the shown week back or forward; never past the week of today.
    func moveWeek(by weeks: Int) async {
        await select(selectedDay.adding(days: 7 * weeks))
    }

    // MARK: - Habits

    @discardableResult
    func create(_ body: HabitBody) async throws -> HabitTracker {
        let created: HabitTracker = try await api.send(.post, "/api/trackers", body: body)
        await load()
        return created
    }

    func update(_ id: String, _ body: HabitBody) async throws {
        let _: HabitTracker = try await api.send(.patch, "/api/trackers/\(id)", body: body)
        await load()
    }

    func setActive(_ id: String, _ active: Bool) async throws {
        let _: HabitTracker = try await api.send(.patch, "/api/trackers/\(id)", body: HabitActiveBody(active: active))
        await load()
    }

    /// The check-in switch, flipped in place so the picker answers at once; put back on failure.
    func setAskInReview(_ id: String, _ on: Bool) async throws {
        setAskLocally(id, on)
        do {
            let _: HabitTracker = try await api.send(.patch, "/api/trackers/\(id)", body: HabitAskBody(askInReview: on))
        } catch {
            setAskLocally(id, !on)
            throw error
        }
    }

    private func setAskLocally(_ id: String, _ on: Bool) {
        guard var grid, let index = grid.trackers.firstIndex(where: { $0.id == id }) else { return }
        grid.trackers[index].askInReview = on
        self.grid = grid
    }

    func delete(_ id: String) async throws {
        let _: Ignored = try await api.send(.delete, "/api/trackers/\(id)")
        await load()
    }

    func reorder(_ ids: [String]) async throws {
        let _: [HabitTracker] = try await api.send(.post, "/api/trackers/reorder", body: HabitReorderBody(ids: ids))
        await load()
    }

    func stats(_ id: String) async throws -> HabitStats {
        try await api.get("/api/trackers/\(id)/stats")
    }

    func history(_ id: String) async throws -> HabitHistory {
        try await api.get("/api/trackers/\(id)/history", query: ["all": "1"])
    }

    func reasons(_ id: String) async throws -> HabitReasons {
        try await api.get("/api/trackers/\(id)/reasons")
    }

    func series(weeks: Int) async throws -> HabitSeries {
        try await api.get("/api/trackers/series", query: ["weeks": String(weeks)])
    }

    // MARK: - Writes

    /// One tap: a yes/no habit toggles, a count adds one, a value habit adds its daily goal.
    func tick(_ habit: Habit, on day: Day) async throws -> Change {
        let previous = habit.cell(on: day)
        if habit.isBool { optimisticToggle(habit.id, day: day) }
        do {
            let result: EntryResult = try await api.send(.post, "/api/trackers/\(habit.id)/tick", body: DayBody(date: day.iso))
            apply(result.row)
            return change(for: result.row, day: day, previous: previous)
        } catch {
            if let previous { restore(habit.id, cell: previous) }
            throw error
        }
    }

    func save(_ habit: Habit, on day: Day, status: EntryStatus, value: Double, note: String) async throws -> Change {
        let previous = habit.cell(on: day)
        let body = EntryBody(date: day.iso, status: status.rawValue, value: status == .skipped ? 0 : value, note: note)
        let result: EntryResult = try await api.send(.put, "/api/trackers/\(habit.id)/entries", body: body)
        apply(result.row)
        return change(for: result.row, day: day, previous: previous)
    }

    func skip(_ habit: Habit, on day: Day) async throws -> Change {
        if habit.cell(on: day)?.status == .skipped { return try await clear(habit, on: day) }
        return try await save(habit, on: day, status: .skipped, value: 0, note: habit.cell(on: day)?.note ?? "")
    }

    func clear(_ habit: Habit, on day: Day) async throws -> Change {
        let previous = habit.cell(on: day)
        guard previous?.hasEntry == true else {
            return Change(habitID: habit.id, day: day, previous: previous, message: "\(habit.name) cleared \(when(day))")
        }
        let result: EntryResult = try await api.send(.delete, "/api/trackers/\(habit.id)/entries/\(day.iso)")
        apply(result.row)
        return change(for: result.row, day: day, previous: previous)
    }

    /// Undo: put the day back to what it was. No value and no status means no entry.
    func revert(_ change: Change) async throws {
        guard let habit = habit(id: change.habitID) else { return }
        if let previous = change.previous, previous.hasEntry {
            _ = try await save(habit, on: change.day, status: previous.status ?? .done, value: previous.value ?? 0, note: previous.note ?? "")
        } else {
            _ = try await clear(habit, on: change.day)
        }
    }

    // MARK: - Private

    private func apply(_ row: Habit) {
        guard var grid, let index = grid.trackers.firstIndex(where: { $0.id == row.id }) else { return }
        guard row.days.first?.date == grid.weekStart else { return }
        grid.trackers[index] = row
        self.grid = grid
    }

    private func optimisticToggle(_ id: String, day: Day) {
        guard var grid, let row = grid.trackers.firstIndex(where: { $0.id == id }),
              let col = grid.trackers[row].days.firstIndex(where: { $0.date == day }) else { return }
        var cell = grid.trackers[row].days[col]
        let wasMet = cell.met && cell.status != .skipped
        cell.met = !wasMet
        cell.value = wasMet ? 0 : 1
        cell.status = .done
        grid.trackers[row].days[col] = cell
        self.grid = grid
    }

    private func restore(_ id: String, cell: HabitDay) {
        guard var grid, let row = grid.trackers.firstIndex(where: { $0.id == id }),
              let col = grid.trackers[row].days.firstIndex(where: { $0.date == cell.date }) else { return }
        grid.trackers[row].days[col] = cell
        self.grid = grid
    }

    private func when(_ day: Day) -> String {
        day == today ? "today" : HabitFormat.shortDay(day)
    }

    private func change(for row: Habit, day: Day, previous: HabitDay?) -> Change {
        let cell = row.cell(on: day)
        let message: String
        if cell?.status == .skipped {
            message = "\(row.name) skipped \(when(day))"
        } else if row.isBool {
            message = "\(row.name) \(cell?.met == true ? "done" : "not done") \(when(day))"
        } else if let value = cell?.value {
            let unit = row.unitLabel.isEmpty ? "" : " " + row.unitLabel
            message = "\(row.name): \(HabitFormat.number(value))\(unit) \(when(day))"
        } else {
            message = "\(row.name) cleared \(when(day))"
        }
        return Change(habitID: row.id, day: day, previous: previous, message: message)
    }
}
