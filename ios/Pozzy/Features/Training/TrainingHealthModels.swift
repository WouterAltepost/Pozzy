import Foundation

/// A running workout as Apple Health has it, in plain numbers: what the source read before it
/// becomes an import item. Kept apart from `HKWorkout` so the mapping can be tested without
/// HealthKit.
nonisolated struct TrainingHealthWorkout: Hashable, Sendable {
    let id: UUID
    let start: Date
    /// Seconds, as the workout reports it (Strava writes its moving time).
    let duration: TimeInterval
    /// Metres; nil when the workout carries no distance.
    let distance: Double?
    /// Beats per minute; nil when no heart rate was recorded.
    let averageHeartRate: Double?

    /// The item `POST /api/training/runs/import` takes: whole metres, seconds and beats, the
    /// workout's UUID as the external id. A workout without a distance goes as 0 m, so the
    /// server skips it as too short instead of the phone deciding.
    var importItem: TrainingImportItem {
        TrainingImportItem(
            externalId: id.uuidString,
            startedAt: start,
            distanceM: Int((distance ?? 0).rounded()),
            durationS: Int(duration.rounded()),
            avgHr: averageHeartRate.map { Int($0.rounded()) }
        )
    }
}

nonisolated struct TrainingImportItem: Encodable, Hashable, Sendable {
    let externalId: String
    let startedAt: Date
    let distanceM: Int
    let durationS: Int
    var avgHr: Int?
}

nonisolated struct TrainingImportBody: Encodable, Sendable {
    let runs: [TrainingImportItem]
}

/// What the server did with one workout. An unknown value from a newer API reads as `.other`.
nonisolated enum TrainingImportStatus: String, Decodable, Hashable, Sendable {
    case created, merged, exists, duplicate, skipped, invalid, other

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TrainingImportStatus(rawValue: raw) ?? .other
    }
}

nonisolated struct TrainingImportResult: Decodable, Hashable, Sendable {
    var externalId: String?
    var status: TrainingImportStatus
    /// For skipped: "future" or "too_short"; for invalid: the validation message.
    var reason: String?
    var run: TrainingRun?
}

/// `POST /api/training/runs/import`: per workout a status, and the counts.
nonisolated struct TrainingImportResponse: Decodable, Hashable, Sendable {
    var results: [TrainingImportResult]
    var created: Int
    var merged: Int
    var exists: Int
    var duplicate: Int
    var skipped: Int
    var invalid: Int

    private enum CodingKeys: String, CodingKey {
        case results, created, merged, exists, duplicate, skipped, invalid
    }

    init(results: [TrainingImportResult], created: Int = 0, merged: Int = 0, exists: Int = 0, duplicate: Int = 0, skipped: Int = 0, invalid: Int = 0) {
        self.results = results
        self.created = created
        self.merged = merged
        self.exists = exists
        self.duplicate = duplicate
        self.skipped = skipped
        self.invalid = invalid
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = try c.decodeIfPresent([TrainingImportResult].self, forKey: .results) ?? []
        created = try c.decodeIfPresent(Int.self, forKey: .created) ?? 0
        merged = try c.decodeIfPresent(Int.self, forKey: .merged) ?? 0
        exists = try c.decodeIfPresent(Int.self, forKey: .exists) ?? 0
        duplicate = try c.decodeIfPresent(Int.self, forKey: .duplicate) ?? 0
        skipped = try c.decodeIfPresent(Int.self, forKey: .skipped) ?? 0
        invalid = try c.decodeIfPresent(Int.self, forKey: .invalid) ?? 0
    }

    /// The runs that are new in Pozzy or took over a hand-logged one, oldest first.
    var newRuns: [TrainingImportResult] {
        results.filter { ($0.status == .created || $0.status == .merged) && $0.run != nil }
    }

    /// Several batches of one import as one answer.
    static func combined(_ parts: [TrainingImportResponse]) -> TrainingImportResponse {
        TrainingImportResponse(
            results: parts.flatMap(\.results),
            created: parts.reduce(0) { $0 + $1.created },
            merged: parts.reduce(0) { $0 + $1.merged },
            exists: parts.reduce(0) { $0 + $1.exists },
            duplicate: parts.reduce(0) { $0 + $1.duplicate },
            skipped: parts.reduce(0) { $0 + $1.skipped },
            invalid: parts.reduce(0) { $0 + $1.invalid }
        )
    }
}

nonisolated struct TrainingAttachBody: Encodable, Sendable {
    let runId: String
}

/// `POST /api/training/sessions/<id>/attach`: the session on the run's day, and the run with
/// where the session came from and the warnings there.
nonisolated struct TrainingAttachResult: Decodable, Sendable {
    var session: TrainingSession
    var run: TrainingRun
}

/// Rating an imported run: effort, knee pain and a note. Nil fields are left out of the body.
nonisolated struct TrainingRateBody: Encodable, Sendable {
    var effort: Int?
    var kneePain: Int?
    var note: String?
}
