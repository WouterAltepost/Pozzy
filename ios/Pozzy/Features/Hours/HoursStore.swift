import Foundation
import Observation

/// Hours for one week: the logs, the totals per area against the targets from Settings, the
/// suggestions from the agenda, and the timer that lives on the device. Writes patch the log
/// list from the server's answer and refresh only the week totals.
@Observable
final class HoursStore {
    private(set) var weekStart: Day
    private(set) var today: Day
    /// The Monday of the week in `logs` and `summary`; nil until the first load.
    private(set) var loadedWeek: Day?
    private(set) var logs: [HoursLog] = []
    private(set) var summary: HoursWeekSummary?
    private(set) var suggestions: HoursSuggestions?
    private(set) var isLoading = false
    var errorMessage: String?

    /// Saved to UserDefaults on every change, so a running timer and its draft survive the app
    /// being closed.
    var timer: HoursTimerState {
        didSet { if timer != oldValue { timer.save(to: defaults) } }
    }

    @ObservationIgnored private let api: API
    @ObservationIgnored private let defaults: UserDefaults

    init(api: API) {
        self.api = api
        self.defaults = .standard
        let now = Day.today()
        today = now
        weekStart = now.monday
        timer = HoursTimerState.load(from: .standard)
    }

    var hasLoaded: Bool { loadedWeek != nil }
    var isCurrentWeek: Bool { weekStart == today.monday }

    /// Days that have logs, newest first, each with its logs.
    var logsByDay: [(day: Day, logs: [HoursLog])] {
        let grouped = Dictionary(grouping: logs, by: \.date)
        return grouped.keys.sorted(by: >).map { day in (day, grouped[day] ?? []) }
    }

    /// The area lines worth showing: every real area, Unassigned only when it has time.
    var areaTotals: [HoursAreaTotal] {
        summary?.areas.filter { $0.areaId != nil || $0.minutes > 0 } ?? []
    }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        let monday = weekStart
        // Suggestions are an extra: a failure there never blocks the page.
        async let suggested = fetchSuggestions()
        do {
            let fetchedLogs: [HoursLog] = try await api.get("/api/hours", query: ["from": monday.iso, "to": monday.adding(days: 6).iso])
            let fetchedSummary: HoursWeekSummary = try await api.get("/api/hours/week", query: ["week_start": monday.iso])
            if monday == weekStart {
                logs = fetchedLogs
                summary = fetchedSummary
                loadedWeek = monday
                errorMessage = nil
            }
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
        if let fresh = await suggested { suggestions = fresh }
    }

    private func fetchSuggestions() async -> HoursSuggestions? {
        try? await api.get("/api/hours/suggestions")
    }

    func setWeek(_ monday: Day) async {
        guard monday != weekStart else { return }
        weekStart = monday
        await load()
    }

    func refreshOnForeground() async {
        guard hasLoaded else { return }
        let now = Day.today()
        if now != today {
            let wasCurrent = isCurrentWeek
            today = now
            if wasCurrent { weekStart = now.monday }
        }
        await load()
    }

    // MARK: - Logs

    func create(_ body: HoursLogBody) async throws -> HoursLog {
        let log: HoursLog = try await api.send(.post, "/api/hours", body: body)
        insert(log)
        await refreshSummary()
        return log
    }

    func update(_ log: HoursLog, with body: HoursLogBody) async throws -> HoursLog {
        let saved: HoursLog = try await api.send(.patch, "/api/hours/\(log.id)", body: body)
        logs.removeAll { $0.id == saved.id }
        insert(saved)
        await refreshSummary()
        return saved
    }

    func delete(_ log: HoursLog) async throws {
        let index = logs.firstIndex { $0.id == log.id }
        logs.removeAll { $0.id == log.id }
        do {
            let _: Ignored = try await api.send(.delete, "/api/hours/\(log.id)")
        } catch {
            if let index { logs.insert(log, at: min(index, logs.count)) }
            throw error
        }
        await refreshSummary()
    }

    private func insert(_ log: HoursLog) {
        guard log.date >= weekStart && log.date <= weekStart.adding(days: 6) else { return }
        logs.removeAll { $0.id == log.id }
        logs.append(log)
        logs.sort { a, b in
            if a.date != b.date { return a.date > b.date }
            return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
        }
    }

    private func refreshSummary() async {
        if let fresh: HoursWeekSummary = try? await api.get("/api/hours/week", query: ["week_start": weekStart.iso]) {
            summary = fresh
        }
    }

    // MARK: - Timer

    func startTimer(at moment: Date = .now) {
        timer.startedAt = moment
    }

    func discardTimer() {
        timer.startedAt = nil
    }

    /// What Stop logs: the elapsed minutes with the timer's area, note and tags.
    func timerBody(at moment: Date = .now) -> HoursLogBody {
        let note = timer.note.trimmingCharacters(in: .whitespacesAndNewlines)
        return HoursLogBody(
            date: nil,
            minutes: min(24 * 60, timer.minutes(at: moment)),
            areaId: timer.areaId,
            tags: HoursFormat.tags(timer.tags),
            note: note.isEmpty ? nil : note
        )
    }

    /// Logs the timer and resets it. Area and tags stay for the next run; the note is cleared.
    func finishTimer(with body: HoursLogBody) async throws -> HoursLog {
        let log = try await create(body)
        timer.startedAt = nil
        timer.note = ""
        return log
    }

    // MARK: - Suggestions

    func accept(_ items: [HoursAcceptItem]) async throws -> [HoursLog] {
        let refs = Set(items.map(\.ref))
        let kept = suggestions
        drop(refs)
        do {
            let result: HoursAcceptResult = try await api.send(.post, "/api/hours/suggestions/accept", body: HoursAcceptBody(items: items))
            for log in result.created { insert(log) }
            await refreshSummary()
            return result.created
        } catch {
            suggestions = kept
            throw error
        }
    }

    func skip(_ refs: [String]) async throws {
        let kept = suggestions
        drop(Set(refs))
        do {
            let _: Ignored = try await api.send(.post, "/api/hours/suggestions/dismiss", body: HoursDismissBody(refs: refs))
        } catch {
            suggestions = kept
            throw error
        }
    }

    /// Take suggestions off the list and recount the per-area summary, as the web app does.
    private func drop(_ refs: Set<String>) {
        guard var current = suggestions else { return }
        current.items.removeAll { refs.contains($0.ref) }
        current.totalMinutes = current.items.reduce(0) { $0 + $1.minutes }
        var perArea: [String: Int] = [:]
        for item in current.items { perArea[item.areaName ?? "Unassigned", default: 0] += item.minutes }
        current.perArea = perArea.map { HoursSuggestionArea(area: $0.key, minutes: $0.value) }.sorted { $0.minutes > $1.minutes }
        suggestions = current
    }
}

nonisolated extension HoursSuggestion {
    /// The suggestion as it would be logged, with the note set to its title.
    var acceptItem: HoursAcceptItem {
        HoursAcceptItem(ref: ref, date: date, minutes: minutes, areaId: areaId, tags: [], note: title)
    }
}
