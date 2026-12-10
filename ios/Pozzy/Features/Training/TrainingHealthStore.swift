import Foundation
import Observation

/// The Apple Health import for Locked In (plan 0d step 4) and the imported runs still waiting
/// for effort and knee pain. App wide, because the app coming to the front, pull to refresh on
/// Today and Locked In, and Settings all import through it.
///
/// The server decides everything about a run (its day, the session it counts for, merging,
/// duplicates); this only reads Health, sends the workouts in batches and keeps the anchor.
/// The anchor is saved after the server took every batch, so a failed upload is read again and
/// a run deleted in Pozzy does not come back.
@Observable
final class TrainingHealthStore {
    /// Switched on in Settings or from the card on Locked In. Off means no import at all.
    private(set) var isEnabled: Bool
    private(set) var isImporting = false
    /// When the last import went through, and one line about it (or why it failed).
    private(set) var lastImportAt: Date?
    private(set) var lastSummary: String?
    private(set) var lastFailed = false
    /// The Locked In card was closed without connecting.
    private(set) var cardDismissed: Bool
    /// Bumps whenever an import or a rating changed runs, so screens that show them reload.
    private(set) var changes = 0
    /// What the last import brought, for the screen on top to show once (see
    /// `trainingHealthToasts`).
    private(set) var announcement: TrainingHealthAnnouncement?
    /// `GET /api/training/runs?to_rate=1`: imported runs of the last 3 days without effort and
    /// knee pain. Empty when the call fails: the Today card is an extra, never a blocker.
    private(set) var toRate: [TrainingRun] = []

    @ObservationIgnored private let api: API
    @ObservationIgnored private let source: any TrainingRunSource
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastAttempt: Date?

    /// The first import reads this far back; later ones this far before the last import, so a
    /// few weeks away from the app still bring every run, and an old history Strava backfills
    /// into Health stays out.
    static let lookBack: TimeInterval = 14 * 24 * 3600
    /// The most workouts `POST /api/training/runs/import` takes in one call.
    static let batchSize = 100
    /// The app coming to the front imports at most this often.
    static let foregroundGap: TimeInterval = 60

    private enum Key {
        static let enabled = "training.health.enabled"
        static let anchor = "training.health.anchor"
        static let lastImportAt = "training.health.lastImportAt"
        static let lastSummary = "training.health.lastSummary"
        static let lastFailed = "training.health.lastFailed"
        static let cardDismissed = "training.health.cardDismissed"
    }

    /// The fake source keeps its settings apart and starts fresh every launch, so UI tests begin
    /// switched off and never touch the real anchor.
    private static let fakeSuite = "pozzy.fake-health"

    init(api: API, source: (any TrainingRunSource)? = nil, defaults: UserDefaults? = nil) {
        self.api = api
        self.source = source ?? TrainingRunSources.make()
        if let defaults {
            self.defaults = defaults
        } else if TrainingRunSources.isFake(), let fake = UserDefaults(suiteName: Self.fakeSuite) {
            fake.removePersistentDomain(forName: Self.fakeSuite)
            self.defaults = fake
        } else {
            self.defaults = .standard
        }
        isEnabled = self.defaults.bool(forKey: Key.enabled)
        cardDismissed = self.defaults.bool(forKey: Key.cardDismissed)
        lastImportAt = self.defaults.object(forKey: Key.lastImportAt) as? Date
        lastSummary = self.defaults.string(forKey: Key.lastSummary)
        lastFailed = self.defaults.bool(forKey: Key.lastFailed)
    }

    var isAvailable: Bool { source.isAvailable }

    /// The one-time card on Locked In: until connected or dismissed.
    var showsConnectCard: Bool { isAvailable && !isEnabled && !cardDismissed }

    // MARK: - Switching

    /// Asks Health for read access (a sheet the first time only), switches the import on and
    /// runs it. Returns the import's answer; nil when access could not be asked or the import
    /// failed (the reason is in `lastSummary`).
    @discardableResult
    func connect() async -> TrainingImportResponse? {
        do {
            try await source.requestAccess()
        } catch {
            record(summary: "Could not ask Apple Health: \(error.localizedDescription)", failed: true, at: nil)
            return nil
        }
        isEnabled = true
        defaults.set(true, forKey: Key.enabled)
        return await importRuns()
    }

    /// Off: nothing is read until switched on again. The anchor stays, so switching back on
    /// brings what was added meanwhile and nothing twice.
    func disconnect() {
        isEnabled = false
        defaults.set(false, forKey: Key.enabled)
    }

    func dismissCard() {
        cardDismissed = true
        defaults.set(true, forKey: Key.cardDismissed)
    }

    // MARK: - Importing

    /// The app came to the front: import, unless one ran less than a minute ago.
    func importIfDue(now: Date = .now) async {
        guard isEnabled else { return }
        if let lastAttempt, now.timeIntervalSince(lastAttempt) < Self.foregroundGap { return }
        await importRuns()
    }

    /// Reads new running workouts and sends them. Nil when switched off, already importing, or
    /// failed (the failure stays in `lastSummary` for Settings; the screens carry on).
    @discardableResult
    func importRuns() async -> TrainingImportResponse? {
        guard isEnabled, source.isAvailable, !isImporting else { return nil }
        isImporting = true
        defer { isImporting = false }
        let started = Date.now
        lastAttempt = started
        do {
            let since = (lastImportAt ?? started).addingTimeInterval(-Self.lookBack)
            let read = try await source.workouts(after: defaults.data(forKey: Key.anchor), startingFrom: since)
            let items = read.workouts.map(\.importItem)
            var parts: [TrainingImportResponse] = []
            for start in stride(from: 0, to: items.count, by: Self.batchSize) {
                let batch = Array(items[start..<min(start + Self.batchSize, items.count)])
                let part: TrainingImportResponse = try await api.send(.post, "/api/training/runs/import", body: TrainingImportBody(runs: batch))
                parts.append(part)
            }
            let response = TrainingImportResponse.combined(parts)
            // Only now that the server has every batch: anything that failed above is read again.
            if let anchor = read.anchor { defaults.set(anchor, forKey: Key.anchor) }
            record(summary: TrainingFormat.importSummary(response), failed: false, at: started)
            if !response.newRuns.isEmpty {
                changes += 1
                if let text = TrainingFormat.importMessage(response, today: Day(started)) {
                    let warned = response.newRuns.contains { !($0.run?.ruleWarnings.isEmpty ?? true) }
                    announcement = TrainingHealthAnnouncement(text: text, hasWarnings: warned, at: started)
                }
                await loadToRate()
            }
            return response
        } catch is CancellationError {
            return nil
        } catch APIError.signedOut {
            return nil
        } catch {
            record(summary: "Import failed: \(error.localizedDescription)", failed: true, at: nil)
            return nil
        }
    }

    /// The announcement, once, while it is fresh; a screen that appears much later does not
    /// show an old import.
    func takeAnnouncement(now: Date = .now, maxAge: TimeInterval = 20) -> TrainingHealthAnnouncement? {
        guard let announcement, now.timeIntervalSince(announcement.at) <= maxAge else { return nil }
        self.announcement = nil
        return announcement
    }

    // MARK: - Rating

    func loadToRate() async {
        if let fresh: [TrainingRun] = try? await api.get("/api/training/runs", query: ["to_rate": "1"]) {
            toRate = fresh
        }
    }

    /// Effort, knee pain and a note on an imported run. The card drops it once either number is
    /// set, as the server does.
    func rate(_ run: TrainingRun, _ body: TrainingRateBody) async throws -> TrainingRun {
        let updated: TrainingRun = try await api.send(.patch, "/api/training/runs/\(run.id)", body: body)
        if updated.effort != nil || updated.kneePain != nil {
            toRate.removeAll { $0.id == run.id }
        }
        changes += 1
        return updated
    }

    // MARK: - Private

    private func record(summary: String, failed: Bool, at date: Date?) {
        lastSummary = summary
        lastFailed = failed
        defaults.set(summary, forKey: Key.lastSummary)
        defaults.set(failed, forKey: Key.lastFailed)
        if let date {
            lastImportAt = date
            defaults.set(date, forKey: Key.lastImportAt)
        }
    }
}

/// A line for the screen on top after an import brought runs.
nonisolated struct TrainingHealthAnnouncement: Identifiable, Hashable, Sendable {
    let id = UUID()
    let text: String
    var hasWarnings = false
    let at: Date
}
