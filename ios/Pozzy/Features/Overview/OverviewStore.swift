import Foundation
import Observation

/// What one widget holds: its last good value and the error of its last load. A widget with an
/// error keeps showing the value it had; without one it shows the error in its own section.
nonisolated struct OverviewSlot<Value: Sendable>: Sendable {
    var value: Value?
    var error: String?
}

/// The briefing endpoint answers `null` until a briefing exists for today.
nonisolated struct OverviewBriefingState: Sendable {
    var briefing: OverviewBriefing?
}

/// The widgets of the Overview. Each one loads on its own, so one failing endpoint never blanks
/// the screen; the first load reveals them together, as the web app's load gate does. Writes
/// patch the widget from the server's answer.
@Observable
final class OverviewStore {
    private(set) var dos = OverviewSlot<[OverviewDo]>()
    private(set) var agenda = OverviewSlot<OverviewAgenda>()
    private(set) var briefing = OverviewSlot<OverviewBriefingState>()
    private(set) var tasks = OverviewSlot<[OverviewTask]>()
    private(set) var habits = OverviewSlot<OverviewHabitWeek>()
    private(set) var hours = OverviewSlot<OverviewHours>()
    private(set) var hourSuggestions: OverviewHourSuggestions?
    private(set) var mail = OverviewSlot<[OverviewEmail]>()
    private(set) var goals = OverviewSlot<OverviewGoals>()
    private(set) var upcoming = OverviewSlot<OverviewUpcoming>()
    private(set) var spend = OverviewSlot<OverviewSpend>()

    private(set) var hasLoaded = false
    private(set) var today = Day.today()
    private(set) var isGeneratingBriefing = false

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    /// Every widget failed: the API is unreachable, so the screen shows one error instead of ten.
    var allFailed: Bool {
        hasLoaded
            && dos.value == nil && agenda.value == nil && briefing.value == nil && tasks.value == nil
            && habits.value == nil && hours.value == nil && mail.value == nil && goals.value == nil
            && upcoming.value == nil && spend.value == nil
            && dos.error != nil
    }

    var firstError: String? {
        [dos.error, agenda.error, tasks.error, goals.error, spend.error].compactMap { $0 }.first
    }

    // MARK: - Loading

    func load() async {
        today = Day.today()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadDos() }
            group.addTask { await self.loadAgenda() }
            group.addTask { await self.loadBriefing() }
            group.addTask { await self.loadTasks() }
            group.addTask { await self.loadHabits() }
            group.addTask { await self.loadHours() }
            group.addTask { await self.loadMail() }
            group.addTask { await self.loadGoals() }
            group.addTask { await self.loadUpcoming() }
            group.addTask { await self.loadSpend() }
        }
        hasLoaded = true
    }

    func loadDos() async {
        let day = today
        await fill(\.dos) { try await self.api.get("/api/dos", query: ["date": day.iso]) }
    }

    func loadAgenda() async {
        let start = Calendar.pozzy.startOfDay(for: today.date)
        let end = Calendar.pozzy.startOfDay(for: today.adding(days: 1).date)
        await fill(\.agenda) {
            try await self.api.get("/api/calendar/events", query: ["start": APIDate.format(start), "end": APIDate.format(end)])
        }
    }

    func loadBriefing() async {
        await fill(\.briefing) {
            let briefing: OverviewBriefing? = try await self.api.getOptional("/api/ai/briefing")
            return OverviewBriefingState(briefing: briefing)
        }
    }

    func loadTasks() async {
        await fill(\.tasks) { try await self.api.get("/api/tasks", query: ["due": "today_or_overdue"]) }
    }

    func loadHabits() async {
        await fill(\.habits) { try await self.api.get("/api/trackers/week") }
    }

    func loadHours() async {
        await fill(\.hours) { try await self.api.get("/api/hours/week") }
        // An extra line under the bars; the widget renders without it.
        hourSuggestions = try? await api.get("/api/hours/suggestions")
    }

    func loadMail() async {
        await fill(\.mail) {
            // `/api/mail/top` without `limit` answers one email instead of `mail_top_count`
            // (its default goes through max(1, 0)), so pass the setting explicitly.
            let settings: OverviewMailSettings? = try? await self.api.get("/api/settings")
            let limit = min(20, max(1, settings?.mailTopCount ?? 5))
            return try await self.api.get("/api/mail/top", query: ["limit": String(limit)])
        }
    }

    func loadGoals() async {
        await fill(\.goals) { try await self.api.get("/api/goals") }
    }

    func loadUpcoming() async {
        await fill(\.upcoming) { try await self.api.get("/api/study/upcoming", query: ["days": "14"]) }
    }

    func loadSpend() async {
        await fill(\.spend) { try await self.api.get("/api/ai/spend") }
    }

    /// Coming back to the app: a new day starts fresh, otherwise the widgets refresh in place.
    func refreshOnForeground() async {
        guard hasLoaded else { return }
        await load()
    }

    private func fill<Value: Sendable>(_ slot: ReferenceWritableKeyPath<OverviewStore, OverviewSlot<Value>>, _ work: () async throws -> Value) async {
        do {
            let value = try await work()
            self[keyPath: slot] = OverviewSlot(value: value, error: nil)
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            self[keyPath: slot].error = error.localizedDescription
        }
    }

    // MARK: - Three do's

    var habitsToday: [OverviewHabit] {
        guard let week = habits.value else { return [] }
        return week.trackers.filter { $0.overviewShows(today: week.today) }
    }

    func toggle(_ item: OverviewDo) async throws {
        patchDo(item.id) { $0.done.toggle() }
        do {
            let updated: OverviewDo = try await api.send(.patch, "/api/dos/\(item.id)", body: OverviewDoneBody(done: !item.done))
            patchDo(item.id) { $0 = updated }
        } catch {
            patchDo(item.id) { $0.done = item.done }
            throw error
        }
    }

    func addDo(_ title: String) async throws {
        let created: OverviewDo = try await api.send(.post, "/api/dos", body: OverviewDoBody(date: today.iso, title: title))
        dos.value = (dos.value ?? []) + [created]
    }

    private func patchDo(_ id: String, _ change: (inout OverviewDo) -> Void) {
        guard let index = dos.value?.firstIndex(where: { $0.id == id }) else { return }
        change(&dos.value![index])
    }

    // MARK: - Tasks

    func complete(_ task: OverviewTask) async throws {
        let before = tasks.value
        tasks.value?.removeAll { $0.id == task.id }
        do {
            let _: Ignored = try await api.send(.post, "/api/tasks/\(task.id)/complete")
        } catch {
            tasks.value = before
            throw error
        }
    }

    // MARK: - Habits

    /// One tap on today: a yes/no habit toggles, a count adds one. Answers the toast text.
    func tick(_ habit: OverviewHabit) async throws -> String {
        let habitDay = habits.value?.today ?? today
        let entry: OverviewHabitEntry = try await api.send(.post, "/api/trackers/\(habit.id)/tick", body: OverviewDateBody(date: habitDay.iso))
        apply(entry.row)
        return entry.row.overviewTickMessage(today: habitDay)
    }

    /// Undo of a tick: the API reverses exactly one tap.
    func untick(_ habit: OverviewHabit) async throws {
        let habitDay = habits.value?.today ?? today
        let entry: OverviewHabitEntry = try await api.send(.post, "/api/trackers/\(habit.id)/untick", body: OverviewDateBody(date: habitDay.iso))
        apply(entry.row)
    }

    private func apply(_ row: OverviewHabit) {
        guard let index = habits.value?.trackers.firstIndex(where: { $0.id == row.id }) else { return }
        habits.value!.trackers[index] = row
    }

    // MARK: - Mail

    func markHandled(_ email: OverviewEmail) async throws {
        let before = mail.value
        mail.value?.removeAll { $0.id == email.id }
        do {
            let _: Ignored = try await api.send(.patch, "/api/mail/emails/\(email.id)", body: OverviewHandledBody(handled: true))
        } catch {
            mail.value = before
            throw error
        }
    }

    func markUnhandled(_ email: OverviewEmail) async throws {
        let _: Ignored = try await api.send(.patch, "/api/mail/emails/\(email.id)", body: OverviewHandledBody(handled: false))
        await loadMail()
    }

    // MARK: - Goals

    func toggle(_ goal: OverviewGoal) async throws {
        let updated: OverviewGoal = try await api.send(.patch, "/api/goals/\(goal.id)", body: OverviewDoneBody(done: !goal.done))
        replace(updated)
    }

    func addOne(_ goal: OverviewGoal) async throws {
        let updated: OverviewGoal = try await api.send(.post, "/api/goals/\(goal.id)/progress", body: OverviewDeltaBody(delta: 1))
        replace(updated)
    }

    private func replace(_ goal: OverviewGoal) {
        guard let index = goals.value?.goals.firstIndex(where: { $0.id == goal.id }) else { return }
        goals.value!.goals[index] = goal
    }

    // MARK: - Briefing

    /// Generate or regenerate today's briefing. Works with AI off: the API writes the
    /// deterministic text then.
    func generateBriefing() async throws {
        isGeneratingBriefing = true
        defer { isGeneratingBriefing = false }
        let fresh: OverviewBriefing = try await api.send(.post, "/api/ai/briefing")
        briefing = OverviewSlot(value: OverviewBriefingState(briefing: fresh), error: nil)
    }

    /// A reply to the briefing: Claude rewrites it and proposes changes (with AI off the note is
    /// kept and quoted). Nothing is applied yet.
    func reply(_ text: String) async throws {
        let fresh: OverviewBriefing = try await api.send(.post, "/api/ai/briefing/notes", body: OverviewNoteBody(text: text))
        briefing = OverviewSlot(value: OverviewBriefingState(briefing: fresh), error: nil)
    }

    /// Apply the ticked proposals of the last note. Answers the toast text and whether all worked.
    func apply(actions: [Int], noteIndex: Int) async throws -> (message: String, ok: Bool) {
        let result: OverviewApplyResult = try await api.send(.post, "/api/ai/briefing/notes/\(noteIndex)/apply", body: OverviewApplyBody(actions: actions))
        briefing = OverviewSlot(value: OverviewBriefingState(briefing: result.briefing), error: nil)
        // An applied change touches other widgets (a do, a task, an email): refresh those.
        async let dos: Void = loadDos()
        async let tasks: Void = loadTasks()
        async let mail: Void = loadMail()
        _ = await (dos, tasks, mail)
        let failed = result.results.filter { !$0.ok }
        if let first = failed.first {
            return ("\(failed.count) of \(result.results.count) changes failed: \(first.message)", false)
        }
        return (result.results.count == 1 ? "Applied 1 change." : "Applied \(result.results.count) changes.", true)
    }
}

nonisolated extension OverviewHabit {
    var overviewIsCount: Bool { type == "weekly_count" }
    var overviewIsBool: Bool { type == "daily_bool" }

    func overviewCell(on day: Day) -> Cell? { days.first { $0.date == day } }

    /// As on the web app's Habits widget: every count habit, and the yes/no habits due today or
    /// already handled today.
    func overviewShows(today: Day) -> Bool {
        if overviewIsCount { return true }
        guard overviewIsBool, let cell = overviewCell(on: today) else { return false }
        return cell.due || cell.met || cell.status == "skipped"
    }

    func overviewDone(today: Day) -> Bool {
        overviewIsCount ? weekMet == true : overviewCell(on: today)?.met == true
    }

    func overviewTickMessage(today: Day) -> String {
        if overviewIsCount {
            let target = targetValue.map { " of \(OverviewFormat.number($0))" } ?? ""
            return "\(name): \(OverviewFormat.number(weekTotal))\(target) this week"
        }
        return "\(name) \(overviewDone(today: today) ? "done" : "not done") today"
    }
}
