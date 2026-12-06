import Foundation
import Observation

/// Settings values, the integrations and the job log. The values are required for the page;
/// the integrations, AI spend and job runs load on their own, so one failing endpoint only
/// shows up in its own row. Writes put the server's answer back into the store.
@Observable
final class SettingsStore {
    private(set) var values: SettingsValues?
    /// The AI switches the API knows about, so a switch missing from the stored row still shows.
    private(set) var defaultAI: [String: Bool] = [:]
    private(set) var isLoading = false
    var errorMessage: String?

    private(set) var jobRuns: [SettingsJobRun]?
    private(set) var jobRunsError: String?

    private(set) var calendarLoaded = false
    private(set) var calendarAccount: SettingsCalendarAccount?
    private(set) var calendarError: String?

    private(set) var mailAccounts: [SettingsMailAccount]?
    private(set) var mailError: String?

    private(set) var spend: SettingsSpend?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    var aiEnabled: [String: Bool] {
        defaultAI.merging(values?.aiEnabled ?? [:]) { $1 }
    }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        async let settings: Void = loadValues()
        async let jobs: Void = loadJobRuns()
        async let calendar: Void = loadCalendar()
        async let mail: Void = loadMailAccounts()
        async let spend: Void = loadSpend()
        _ = await (settings, jobs, calendar, mail, spend)
    }

    func loadValues() async {
        do {
            async let stored: SettingsValues = api.get("/api/settings")
            async let defaults: SettingsDefaults = api.get("/api/settings/defaults")
            let (loaded, known) = try await (stored, defaults)
            values = loaded
            defaultAI = known.aiEnabled ?? [:]
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadJobRuns() async {
        do {
            jobRuns = try await api.get("/api/settings/job-runs", query: ["limit": "50"])
            jobRunsError = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            jobRunsError = error.localizedDescription
        }
    }

    func loadCalendar() async {
        do {
            calendarAccount = try await api.getOptional("/api/calendar/account")
            calendarLoaded = true
            calendarError = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            calendarError = error.localizedDescription
        }
    }

    func loadMailAccounts() async {
        do {
            mailAccounts = try await api.get("/api/mail/accounts")
            mailError = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            mailError = error.localizedDescription
        }
    }

    func loadSpend() async {
        spend = try? await api.get("/api/ai/spend")
    }

    // MARK: - Settings values

    /// PUT only the keys in `body`; the API answers with every setting.
    func save(_ body: some Encodable & Sendable) async throws {
        let updated: SettingsValues = try await api.send(.put, "/api/settings", body: body)
        values = updated
    }

    // MARK: - Calendar

    /// Selection, write calendar and sync switch go to the account; the area per calendar is a setting.
    func saveCalendar(urls: [String], writeURL: String?, enabled: Bool, areas: [String: String]) async throws {
        var selected = urls
        if let writeURL, !selected.contains(writeURL) { selected.append(writeURL) }
        let account: SettingsCalendarAccount = try await api.send(
            .put, "/api/calendar/account",
            body: SettingsCalendarAccountBody(calendarUrls: selected, writeCalendarUrl: writeURL, enabled: enabled)
        )
        calendarAccount = account
        try await save(SettingsCalendarAreasBody(calendarAreas: areas.filter { selected.contains($0.key) }))
    }

    /// Refresh the calendar list from iCloud. Answers how many calendars it found.
    func discoverCalendars() async throws -> Int {
        do {
            let result: SettingsDiscoverResult = try await api.send(.post, "/api/calendar/account/discover")
            calendarAccount = result.account
            return result.account.knownCalendars.count
        } catch {
            await loadCalendar()
            throw error
        }
    }

    /// Run the CalDAV sync now. Answers the server's summary; a partial sync is not an error.
    func syncCalendar() async throws -> (message: String, ok: Bool) {
        do {
            let result: SettingsCalendarSyncResult = try await api.send(.post, "/api/calendar/sync")
            if let account = result.account { calendarAccount = account }
            await loadJobRuns()
            return (result.message, result.ok)
        } catch {
            await loadCalendar()
            throw error
        }
    }

    // MARK: - Mail

    func setEnabled(_ account: SettingsMailAccount, _ enabled: Bool) async throws {
        patchMail(account.id) { $0.enabled = enabled }
        do {
            let updated: SettingsMailAccount = try await api.send(.patch, "/api/mail/accounts/\(account.id)", body: SettingsEnabledBody(enabled: enabled))
            patchMail(account.id) { $0 = updated }
        } catch {
            patchMail(account.id) { $0.enabled = account.enabled }
            throw error
        }
    }

    /// A live IMAP login. Answers the status line; a failure is stored on the account by the API.
    func test(_ account: SettingsMailAccount) async throws -> String {
        do {
            let result: SettingsMailTestResult = try await api.send(.post, "/api/mail/accounts/\(account.id)/test")
            patchMail(account.id) { $0 = result.account }
            return "OK, \(result.messages ?? 0) messages in INBOX"
        } catch {
            await loadMailAccounts()
            throw error
        }
    }

    /// Fetch and classify every enabled account now. Answers the summary line.
    func syncMail() async throws -> String {
        let result: SettingsMailSyncResult = try await api.send(.post, "/api/mail/sync")
        await loadMailAccounts()
        let inserted = result.accounts.reduce(0) { $0 + ($1.inserted ?? 0) }
        let failed = result.accounts.filter { $0.error != nil }.count
        var text = "Synced \(inserted) new \(inserted == 1 ? "email" : "emails"), \(result.classified?.classified ?? 0) classified."
        if failed > 0 { text += " \(failed) \(failed == 1 ? "account" : "accounts") failed." }
        return text
    }

    private func patchMail(_ id: String, _ change: (inout SettingsMailAccount) -> Void) {
        guard let index = mailAccounts?.firstIndex(where: { $0.id == id }) else { return }
        change(&mailAccounts![index])
    }
}

/// The AI spend screen's data. It has its own store because the Overview pushes the screen too.
@Observable
final class SettingsSpendStore {
    private(set) var spend: SettingsSpend?
    var errorMessage: String?
    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    func load() async {
        do {
            spend = try await api.get("/api/ai/spend")
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
