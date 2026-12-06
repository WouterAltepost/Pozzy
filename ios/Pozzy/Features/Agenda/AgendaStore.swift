import Foundation
import Observation

/// The agenda for the week around the chosen day (events from the local iCloud mirror plus
/// scheduled tasks), the iCloud account with its sync status, and every write to an event.
/// The whole week is loaded at once so moving between its days needs no call and the week strip
/// can mark the days that have something on.
@Observable
final class AgendaStore {
    private(set) var selectedDay: Day
    private(set) var today: Day
    /// The Monday of the week in `events` and `tasks`; nil until the first load.
    private(set) var loadedWeek: Day?
    private(set) var events: [AgendaEvent] = []
    private(set) var tasks: [AgendaScheduledTask] = []
    private(set) var account: AgendaAccount?
    private(set) var accountLoaded = false
    private(set) var isLoading = false
    private(set) var isSyncing = false
    /// The last Sync now answer, shown under the sync status until the next one.
    private(set) var syncMessage: String?
    private(set) var syncFailed = false
    var errorMessage: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
        let now = Day.today()
        today = now
        selectedDay = now
    }

    var hasLoaded: Bool { loadedWeek != nil }
    /// True while the chosen day's week is still on its way.
    var isWeekPending: Bool { loadedWeek != selectedDay.monday }

    func items(on day: Day) -> [AgendaDayItem] {
        guard loadedWeek == day.monday else { return [] }
        return AgendaFormat.items(on: day, events: events, tasks: tasks)
    }

    func hasItems(on day: Day) -> Bool { !items(on: day).isEmpty }

    func event(id: String) -> AgendaEvent? { events.first { $0.id == id } }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        let monday = selectedDay.monday
        async let account = fetchAccount()
        do {
            let range: AgendaRange = try await api.get("/api/calendar/events", query: [
                "start": APIDate.format(AgendaFormat.dayStart(monday)),
                "end": APIDate.format(AgendaFormat.dayStart(monday.adding(days: 7))),
            ])
            // A newer load for another week may have started meanwhile; keep the newest.
            if monday == selectedDay.monday {
                events = range.events
                tasks = range.tasks
                loadedWeek = monday
                errorMessage = nil
            }
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
        // The account only feeds the sync status; a failure there never blocks the agenda.
        if case .success(let fetched) = await account {
            self.account = fetched
            accountLoaded = true
        }
    }

    private func fetchAccount() async -> Result<AgendaAccount?, any Error> {
        do {
            let account: AgendaAccount? = try await api.getOptional("/api/calendar/account")
            return .success(account)
        } catch {
            return .failure(error)
        }
    }

    func select(_ day: Day) async {
        let needsWeek = day.monday != loadedWeek
        selectedDay = day
        if needsWeek { await load() }
    }

    /// Coming back to the app: after midnight move the selection along if it was on today.
    func refreshOnForeground() async {
        guard hasLoaded else { return }
        let now = Day.today()
        if now != today {
            if selectedDay == today { selectedDay = now }
            today = now
        }
        await load()
    }

    // MARK: - Sync

    /// Sync now: the server fetches iCloud, then the week reloads from the mirror.
    func sync() async {
        isSyncing = true
        defer { isSyncing = false }
        do {
            let result: AgendaSyncResult = try await api.send(.post, "/api/calendar/sync")
            if let fresh = result.account { account = fresh }
            syncMessage = result.message
            syncFailed = !result.ok
        } catch is CancellationError {
            return
        } catch APIError.signedOut {
            return
        } catch {
            syncMessage = error.localizedDescription
            syncFailed = true
            // The server records the error on the account; show it in the status line.
            if case .success(let fetched) = await fetchAccount() { account = fetched }
            return
        }
        await load()
    }

    // MARK: - Writes

    func create(_ body: AgendaEventBody) async throws -> AgendaEvent {
        let event: AgendaEvent = try await api.send(.post, "/api/calendar/events", body: body)
        place(event)
        return event
    }

    func update(_ event: AgendaEvent, with body: AgendaEventBody) async throws -> AgendaEvent {
        let updated: AgendaEvent = try await api.send(.put, "/api/calendar/events/\(event.id)", body: body)
        events.removeAll { $0.id == updated.id }
        place(updated)
        // Moving an event that belongs to a task moves the task too: fetch the week again.
        if updated.taskId != nil { await load() }
        return updated
    }

    func delete(_ event: AgendaEvent) async throws {
        let _: Ignored = try await api.send(.delete, "/api/calendar/events/\(event.id)")
        events.removeAll { $0.id == event.id }
    }

    /// Put an event the server returned into the loaded week if it falls in it.
    private func place(_ event: AgendaEvent) {
        guard let loadedWeek else { return }
        let from = AgendaFormat.dayStart(loadedWeek)
        let to = AgendaFormat.dayStart(loadedWeek.adding(days: 7))
        guard event.start < to && event.end > from else { return }
        events.removeAll { $0.id == event.id }
        events.append(event)
        events.sort { ($0.start, $0.title) < ($1.start, $1.title) }
    }
}
