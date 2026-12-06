import Foundation
import Observation

/// One week's review at a time, plus the list of past reviews for the week menu. The draft
/// (Claude, or the rules fallback when AI is off) and every number come from the API.
@Observable
final class ReviewStore {
    enum Action: Equatable { case generate, refreshStats, save, finalize }

    /// The Monday of the week on screen.
    private(set) var week: Day
    private(set) var thisWeek: Day
    /// The review of `week`, nil when there is none yet.
    private(set) var review: ReviewRecord?
    /// True once `week` has loaded (with or without a review).
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var pending: Action?
    private(set) var history: [ReviewSummary] = []
    /// Goals the last finalize created, shown under the finalized review until the week changes.
    private(set) var createdGoals: [ReviewCreatedGoal] = []
    var errorMessage: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
        let monday = Day.today().monday
        week = monday
        thisWeek = monday
    }

    var isThisWeek: Bool { week == thisWeek }
    var isLocked: Bool { review?.finalized == true }

    // MARK: - Loading

    func load() async {
        let requested = week
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded: ReviewRecord? = try await api.getOptional("/api/reviews/\(requested.iso)")
            guard requested == week else { return } // the week changed while this was loading
            review = loaded
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            guard requested == week else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Past reviews for the week menu. A failure only leaves the menu shorter.
    func loadHistory() async {
        if let list: [ReviewSummary] = try? await api.get("/api/reviews") {
            history = list
        }
    }

    /// Weeks after this one have nothing to review yet.
    func select(week target: Day) async {
        let monday = min(target.monday, thisWeek)
        guard monday != week else { return }
        week = monday
        review = nil
        hasLoaded = false
        errorMessage = nil
        createdGoals = []
        await load()
    }

    /// Coming back after a Monday has passed moves "this week" along.
    func refreshThisWeek() {
        thisWeek = Day.today().monday
    }

    // MARK: - Writes

    /// Computes the numbers and drafts the reflection and next week's focus. Replaces an
    /// unfinalized draft's reflection and focus; notes stay.
    func generate() async throws {
        let target = week
        try await run(.generate) {
            let fresh: ReviewRecord = try await self.api.send(.post, "/api/reviews/\(target.iso)/generate")
            self.apply(fresh)
            await self.loadHistory()
        }
    }

    /// Recomputes the numbers only, without AI and without touching the text.
    func refreshStats() async throws {
        let target = week
        try await run(.refreshStats) {
            let fresh: ReviewRecord = try await self.api.send(.post, "/api/reviews/\(target.iso)/refresh-stats")
            self.apply(fresh)
        }
    }

    /// `week` is passed in, not read here: the field may belong to a week the screen just left.
    func saveNotes(_ notes: String, week target: Day) async throws {
        try await run(.save) {
            let fresh: ReviewRecord = try await self.api.send(.patch, "/api/reviews/\(target.iso)", body: ReviewNotesBody(notes: notes))
            self.apply(fresh)
        }
    }

    func saveFocus(_ items: [ReviewFocusItem]) async throws {
        let target = week
        try await run(.save) {
            let fresh: ReviewRecord = try await self.api.send(.patch, "/api/reviews/\(target.iso)", body: ReviewFocusBody(nextWeekFocus: items))
            self.apply(fresh)
        }
    }

    /// Saves the notes and the focus list as they are on screen, then finalizes: the API makes
    /// next week's goals from the focus list and locks the review.
    func finalize(notes: String) async throws -> [ReviewCreatedGoal] {
        guard let review else { return [] }
        let target = week
        let focus = review.nextWeekFocus
        return try await run(.finalize) {
            let body = ReviewNotesAndFocusBody(notes: notes, nextWeekFocus: focus)
            let saved: ReviewRecord = try await self.api.send(.patch, "/api/reviews/\(target.iso)", body: body)
            self.apply(saved)
            let result: ReviewFinalizeResult = try await self.api.send(.post, "/api/reviews/\(target.iso)/finalize")
            self.apply(result.review)
            if target == self.week { self.createdGoals = result.createdGoals }
            await self.loadHistory()
            return result.createdGoals
        }
    }

    // MARK: - Private

    /// Writes run one after another, in the order they were asked for, so a notes save that
    /// is still in flight lands before a new draft or the finalize.
    @ObservationIgnored private var tail: Task<Void, Never>?

    private func run<T: Sendable>(_ action: Action, _ work: @escaping @MainActor () async throws -> T) async throws -> T {
        pending = action
        defer { if pending == action { pending = nil } }
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            return try await work()
        }
        tail = Task { _ = try? await task.value }
        return try await task.value
    }

    private func apply(_ fresh: ReviewRecord) {
        guard fresh.weekStart == week else { return }
        review = fresh
        hasLoaded = true
    }
}
