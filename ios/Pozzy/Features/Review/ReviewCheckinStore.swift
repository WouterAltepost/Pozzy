import Foundation
import Observation

/// One week's check-in while its form is open. The form edits a local draft; every change is
/// saved a moment later as a whole (draft fields plus the habits answered), and the server's
/// answer only refreshes what the server owns (status, day grids, flags), never what is being
/// typed. Once the report has gone out the API answers 409 and the form turns read-only.
@Observable
final class ReviewCheckinStore {
    enum SaveState: Equatable { case idle, saving, saved, failed(String) }

    let week: Day
    /// The last payload from the server: habit cards, reason buttons, tag suggestions, status.
    private(set) var checkin: ReviewCheckin?
    var draft = ReviewCheckinDraft()
    /// Answers by habit id. Only habits answered before or touched now are sent.
    var answers: [String: ReviewAnswerDraft] = [:]
    private(set) var saveState: SaveState = .idle
    private(set) var locked = false
    /// The day being ticked from a habit card, for its spinner.
    private(set) var ticking: Day?
    var errorMessage: String?

    @ObservationIgnored private let api: API
    /// What the server holds, so a save only goes out when something changed.
    @ObservationIgnored private var saved: (draft: ReviewCheckinDraft, answers: [String: ReviewAnswerDraft])?
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var tail: Task<Void, Never>?

    init(api: API, week: Day) {
        self.api = api
        self.week = week
    }

    var hasLoaded: Bool { checkin != nil }
    var isSubmitted: Bool { checkin?.submittedAt != nil }
    var isDirty: Bool {
        guard let saved else { return false }
        return saved.draft != draft || saved.answers != answers
    }

    func answer(for habitID: String) -> ReviewAnswerDraft { answers[habitID] ?? ReviewAnswerDraft() }

    // MARK: - Loading

    /// The first load fills the form; later loads only refresh the server's part.
    func load() async {
        do {
            let fresh: ReviewCheckin = try await api.get("/api/reviews/\(week.iso)/checkin")
            if saved == nil {
                draft = ReviewCheckinDraft(fresh.checkin)
                answers = Dictionary(uniqueKeysWithValues: fresh.habits.compactMap { habit in
                    habit.answer.map { (habit.id, ReviewAnswerDraft($0)) }
                })
                saved = (draft, answers)
            }
            checkin = fresh
            locked = fresh.status == .sent
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Saving

    /// Called on every change: saves a second after the last one.
    func changed() {
        guard isDirty, !locked else { return }
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            try? await self?.save()
        }
    }

    /// Saves now if anything changed (leaving a step, closing the form).
    func flush() async throws {
        debounce?.cancel()
        guard isDirty, !locked else { return }
        try await save()
    }

    func submit() async throws {
        debounce?.cancel()
        try await save(submit: true)
    }

    private func save(submit: Bool = false) async throws {
        // Saves run one after another, so an older draft never lands after a newer one.
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            try await self.send(submit: submit)
        }
        tail = Task { _ = try? await task.value }
        try await task.value
    }

    private func send(submit: Bool) async throws {
        guard submit || isDirty, !locked else { return }
        let sentDraft = draft
        let sentAnswers = answers
        let body = ReviewCheckinBody(
            draft: sentDraft,
            habits: sentAnswers.sorted { $0.key < $1.key }.map { id, answer in
                ReviewCheckinBody.Answer(trackerId: id, blockers: answer.blockers, helpers: answer.helpers, note: answer.note)
            },
            submit: submit
        )
        saveState = .saving
        do {
            let fresh: ReviewCheckin = try await api.send(.put, "/api/reviews/\(week.iso)/checkin", body: body)
            saved = (sentDraft, sentAnswers)
            checkin = fresh
            saveState = isDirty ? .idle : .saved
            if isDirty { changed() }
        } catch APIError.server(let code, let message, _) where code == "checkin_locked" {
            locked = true
            saveState = .failed(message)
            throw APIError.server(code: code, message: message, status: 409)
        } catch is CancellationError {
            saveState = .idle
            throw CancellationError()
        } catch {
            saveState = .failed(error.localizedDescription)
            throw error
        }
    }

    // MARK: - Habits

    /// Ticks (or unticks) today on a yes/no habit from its card, then refreshes the cards so the
    /// flags follow. The answer being written stays as it is.
    func toggle(_ habit: ReviewCheckinHabit, on day: Day) async throws {
        ticking = day
        defer { ticking = nil }
        let _: Ignored = try await api.send(.post, "/api/trackers/\(habit.id)/tick", body: DayBody(date: day.iso))
        await load()
    }
}
