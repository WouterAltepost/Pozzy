import Foundation
import Observation

/// Project Locked In: the block overview and one week of it, and every write to a session or a
/// run. A write patches the session it got back at once; the week's totals, the long run chart
/// and the recent runs come from the API, so the store then reloads both quietly instead of
/// counting anything itself.
@Observable
final class TrainingStore {
    private(set) var overview: TrainingOverview?
    private(set) var week: TrainingWeek?
    /// The Monday of the week on screen; nil means the API's current week.
    private(set) var weekStart: Day?
    private(set) var loadingWeek = false
    var errorMessage: String?
    /// A week that failed to load after the page did; shown in the week section only.
    var weekError: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    var hasLoaded: Bool { overview != nil }
    var plan: TrainingPlan? { overview?.plan ?? week?.plan }

    /// The first and last Monday of the block, for the week arrows.
    var firstMonday: Day? { plan?.startDate.monday }
    var lastMonday: Day? { plan?.raceDate.monday }

    var shownMonday: Day? { week?.weekStart ?? weekStart }

    var canGoBack: Bool {
        guard let shown = shownMonday, let first = firstMonday else { return false }
        return shown > first
    }

    var canGoForward: Bool {
        guard let shown = shownMonday, let last = lastMonday else { return false }
        return shown < last
    }

    // MARK: - Loading

    func load() async {
        do {
            async let overviewCall: TrainingOverview = api.get("/api/training")
            async let weekCall: TrainingWeek = api.get("/api/training/week", query: weekQuery)
            let (freshOverview, freshWeek) = try await (overviewCall, weekCall)
            overview = freshOverview
            // Before the block starts, open on its first week instead of an empty one.
            if weekStart == nil, let plan = freshOverview.plan, freshOverview.today < plan.startDate {
                weekStart = plan.startDate.monday
                week = try await api.get("/api/training/week", query: weekQuery)
            } else {
                week = freshWeek
            }
            errorMessage = nil
            weekError = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func showWeek(_ monday: Day) async {
        weekStart = monday
        await loadWeek()
    }

    func step(by weeks: Int) async {
        guard let shown = shownMonday else { return }
        await showWeek(shown.adding(days: 7 * weeks))
    }

    func showCurrentWeek() async {
        guard let today = overview?.today else { return }
        await showWeek(today.monday)
    }

    private var weekQuery: [String: String] {
        weekStart.map { ["week_start": $0.iso] } ?? [:]
    }

    private func loadWeek() async {
        loadingWeek = true
        defer { loadingWeek = false }
        do {
            week = try await api.get("/api/training/week", query: weekQuery)
            weekError = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            weekError = error.localizedDescription
        }
    }

    /// After a write: the week and the overview again, without showing an error over the page
    /// (the write itself already succeeded).
    func refresh() async {
        if let fresh: TrainingWeek = try? await api.get("/api/training/week", query: weekQuery) { week = fresh }
        if let fresh: TrainingOverview = try? await api.get("/api/training") { overview = fresh }
    }

    func session(id: String) -> TrainingSession? {
        week?.days.lazy.flatMap(\.sessions).first { $0.id == id }
    }

    // MARK: - Sessions

    @discardableResult
    func setStatus(_ session: TrainingSession, _ status: String, note: String? = nil) async throws -> TrainingSession {
        let body = TrainingStatusBody(status: status, note: note)
        let updated: TrainingSession = try await api.send(.put, "/api/training/sessions/\(session.id)/status", body: body)
        apply(updated)
        await refresh()
        return updated
    }

    /// Applies the knee hint: this long run keeps the last long run's distance.
    @discardableResult
    func hold(_ session: TrainingSession) async throws -> TrainingSession {
        let updated: TrainingSession = try await api.send(.post, "/api/training/sessions/\(session.id)/hold")
        apply(updated)
        await refresh()
        return updated
    }

    func options(for session: TrainingSession, weekStart: Day?) async throws -> TrainingOptions {
        try await api.get("/api/training/sessions/\(session.id)/options", query: weekStart.map { ["week_start": $0.iso] } ?? [:])
    }

    func move(_ session: TrainingSession, to day: Day) async throws -> TrainingMoveResult {
        let result: TrainingMoveResult = try await api.send(.patch, "/api/training/sessions/\(session.id)", body: TrainingMoveBody(date: day.iso))
        await refresh()
        return result
    }

    func swap(_ session: TrainingSession, with otherID: String) async throws -> TrainingSwapResult {
        let result: TrainingSwapResult = try await api.send(.post, "/api/training/sessions/\(session.id)/swap", body: TrainingSwapBody(otherId: otherID))
        await refresh()
        return result
    }

    // MARK: - Runs

    func deleteRun(_ run: TrainingRun) async throws {
        let _: Ignored = try await api.send(.delete, "/api/training/runs/\(run.id)")
        await refresh()
    }

    /// The runs of the week on screen that count for no session, when `day` is in that week:
    /// what a run session there can take (attach).
    func extraRuns(inWeekOf day: Day) -> [TrainingRun] {
        guard let week, week.days.contains(where: { $0.date == day }) else { return [] }
        return week.days.flatMap(\.extraRuns)
    }

    /// Counts an extra run for a run session; the session moves to the run's day. The answer's
    /// run says where it came from and which of Wouter's rules that day breaks.
    func attach(_ run: TrainingRun, to session: TrainingSession) async throws -> TrainingAttachResult {
        let result: TrainingAttachResult = try await api.send(.post, "/api/training/sessions/\(session.id)/attach", body: TrainingAttachBody(runId: run.id))
        await refresh()
        return result
    }

    // MARK: - Private

    /// Puts a session the API sent back in place, when it is still on the same day of the week
    /// on screen; anything else waits for the refresh.
    private func apply(_ session: TrainingSession) {
        guard var week, let dayIndex = week.days.firstIndex(where: { $0.date == session.date }),
              let index = week.days[dayIndex].sessions.firstIndex(where: { $0.id == session.id }) else { return }
        week.days[dayIndex].sessions[index] = session
        self.week = week
    }
}
