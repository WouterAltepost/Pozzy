import Foundation
import Observation

/// The unified inbox: the filtered list, the counts, the accounts for the filter, and every
/// write the app may make. Mail is read-only on the IMAP side; the only writes are Pozzy's own
/// fields (handled, overrides, task from email, reclassify) and Sync now.
@Observable
final class MailStore {
    private(set) var emails: [MailMessage] = []
    private(set) var accounts: [MailInboxAccount] = []
    private(set) var counts: MailCounts?
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var isSyncing = false
    var errorMessage: String?
    var filters = MailFilters()

    @ObservationIgnored private let api: API
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(api: API) { self.api = api }

    // MARK: - Loading

    /// The list and the counts together. A filter change while a load is in flight wins: the
    /// older answer is dropped.
    func load() async {
        generation += 1
        let current = generation
        isLoading = true
        defer { if current == generation { isLoading = false } }
        do {
            async let list: [MailMessage] = api.get("/api/mail/emails", query: filters.query)
            async let counted: MailCounts = api.get("/api/mail/counts")
            let (emails, counts) = try await (list, counted)
            guard current == generation else { return }
            self.emails = emails
            self.counts = counts
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            guard current == generation else { return }
            errorMessage = error.localizedDescription
        }
        if accounts.isEmpty { await loadAccounts() }
    }

    /// Accounts only feed the filter and the empty state, so a failure here stays quiet.
    func loadAccounts() async {
        if let loaded: [MailInboxAccount] = try? await api.get("/api/mail/accounts") {
            accounts = loaded.sorted { ($0.sortOrder, $0.label) < ($1.sortOrder, $1.label) }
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

    func account(_ id: String?) -> MailInboxAccount? {
        guard let id else { return nil }
        return accounts.first { $0.id == id }
    }

    // MARK: - Reads

    /// The detail: the list row plus the snippet and the linked task.
    func detail(_ id: String) async throws -> MailMessage {
        try await api.get("/api/mail/emails/\(id)")
    }

    // MARK: - Writes

    func setHandled(_ email: MailMessage, _ handled: Bool) async throws -> MailMessage {
        try await patch(email, .handled(handled))
    }

    func setPriority(_ email: MailMessage, _ value: Int?) async throws -> MailMessage {
        try await patch(email, .priority(value))
    }

    func setCategory(_ email: MailMessage, _ value: String?) async throws -> MailMessage {
        try await patch(email, .category(value))
    }

    func setArea(_ email: MailMessage, _ value: String?) async throws -> MailMessage {
        try await patch(email, .area(value))
    }

    func clearOverrides(_ email: MailMessage) async throws -> MailMessage {
        try await patch(email, .clearOverrides)
    }

    func createTask(_ email: MailMessage, due: Day? = nil) async throws -> MailTaskResult {
        try await api.send(.post, "/api/mail/emails/\(email.id)/task", body: MailTaskBody(dueDate: due?.iso))
    }

    func reclassify(_ email: MailMessage) async throws -> MailMessage {
        let updated: MailMessage = try await api.send(.post, "/api/mail/emails/\(email.id)/reclassify")
        apply(updated)
        return updated
    }

    /// Fetch new mail on every enabled account and classify it, then reload what is stored.
    func sync() async throws -> MailSyncResult {
        isSyncing = true
        defer { isSyncing = false }
        let result: MailSyncResult = try await api.send(.post, "/api/mail/sync")
        counts = result.counts
        await loadAccounts()
        await load()
        return result
    }

    /// Undo of a handled change from the list: write it back and reload so the row returns to
    /// its place.
    func undoHandled(_ email: MailMessage) async throws {
        let _: MailMessage = try await api.send(.patch, "/api/mail/emails/\(email.id)", body: MailEmailPatchBody.handled(email.handled))
        await load()
    }

    // MARK: - Private

    private func patch(_ email: MailMessage, _ body: MailEmailPatchBody) async throws -> MailMessage {
        let updated: MailMessage = try await api.send(.patch, "/api/mail/emails/\(email.id)", body: body)
        apply(updated)
        if let fresh: MailCounts = try? await api.get("/api/mail/counts") { counts = fresh }
        return updated
    }

    /// Replace the row; a row whose handled state no longer fits the mode leaves the list.
    private func apply(_ updated: MailMessage) {
        guard let index = emails.firstIndex(where: { $0.id == updated.id }) else { return }
        if filters.mode.includes(handled: updated.handled) {
            emails[index] = updated.merged(over: emails[index])
        } else {
            emails.remove(at: index)
        }
    }
}
