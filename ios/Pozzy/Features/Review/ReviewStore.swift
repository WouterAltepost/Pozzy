import Foundation
import Observation

/// The weekly review archive: one row per week, newest first, and the report PDF behind each
/// one. Every number and status comes from the API.
@Observable
final class ReviewStore {
    private(set) var rows: [ReviewArchiveRow] = []
    private(set) var hasLoaded = false
    /// The week whose PDF or email is on its way, for a spinner on its row.
    private(set) var busyWeek: Day?
    var errorMessage: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    func load() async {
        do {
            rows = try await api.get("/api/reviews")
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Downloads the week's PDF to a temporary file named like the email attachment, for
    /// QuickLook and the share sheet.
    func reportFile(_ week: Day) async throws -> URL {
        busyWeek = week
        defer { if busyWeek == week { busyWeek = nil } }
        let data = try await api.file("/api/reviews/\(week.iso)/report.pdf")
        let url = FileManager.default.temporaryDirectory.appending(path: ReviewFormat.reportFilename(week))
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Emails the stored report again (no new text is written).
    func emailAgain(_ week: Day) async throws {
        busyWeek = week
        defer { if busyWeek == week { busyWeek = nil } }
        let _: Ignored = try await api.send(.post, "/api/reviews/\(week.iso)/report", body: ReviewResendBody())
        await load()
    }

    func legacy(_ week: Day) async throws -> ReviewLegacyRecord? {
        try await api.getOptional("/api/reviews/\(week.iso)")
    }
}

/// What Today shows about the weekly check-in: the card while one is open and the intention
/// for the running week. Shared through the environment so the check-in sheet can refresh it.
/// A failure only hides the card; Today never waits on it.
@Observable
final class ReviewTodayStore {
    private(set) var info: ReviewTodayInfo?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    func load() async {
        if let fresh: ReviewTodayInfo = try? await api.get("/api/reviews/checkin") {
            info = fresh
        }
    }
}
