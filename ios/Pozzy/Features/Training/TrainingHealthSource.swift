import Foundation
import HealthKit

/// Where imported runs come from: Apple Health on the phone, or a fixed list for UI tests and
/// the Simulator. The anchor is opaque to the caller; it is saved only after the server took
/// the workouts, so a failed upload is read again next time.
protocol TrainingRunSource: AnyObject {
    /// False where Health does not exist (an iPad without Health, for one).
    var isAvailable: Bool { get }
    /// Shows the Health permission sheet the first time. iOS never says whether reading was
    /// allowed; a denied read simply finds no workouts.
    func requestAccess() async throws
    /// Running workouts added since `anchor` (all of them when nil) that started at or after
    /// `start`, oldest first, and the anchor to save once they are imported.
    func workouts(after anchor: Data?, startingFrom start: Date) async throws -> (workouts: [TrainingHealthWorkout], anchor: Data?)
}

nonisolated enum TrainingRunSources {
    /// The launch environment key for the fake source: a JSON list of workouts (see
    /// `TrainingFakeRunSource`). Debug builds only.
    static let fakeKey = "POZZY_FAKE_HEALTH_RUNS"
}

extension TrainingRunSources {
    /// HealthKit, unless a debug build was launched with fake runs.
    static func make(environment: [String: String] = ProcessInfo.processInfo.environment) -> any TrainingRunSource {
        #if DEBUG
        if let json = environment[fakeKey], !json.isEmpty {
            return TrainingFakeRunSource(json: json)
        }
        #endif
        return TrainingHealthKitSource()
    }

    /// Whether this launch uses the fake source, so its settings start fresh each launch.
    static func isFake(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        #if DEBUG
        return !(environment[fakeKey] ?? "").isEmpty
        #else
        return false
        #endif
    }
}

// MARK: - HealthKit

/// Reads running workouts from every source (Strava now, a watch later) with an anchored query.
/// Read only: it asks for workouts, running distance and heart rate, and writes nothing.
final class TrainingHealthKitSource: TrainingRunSource {
    private let store = HKHealthStore()

    private static let distanceType = HKQuantityType(.distanceWalkingRunning)
    private static let heartRateType = HKQuantityType(.heartRate)

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccess() async throws {
        let read: Set<HKObjectType> = [HKObjectType.workoutType(), Self.distanceType, Self.heartRateType]
        try await store.requestAuthorization(toShare: [], read: read)
    }

    func workouts(after anchor: Data?, startingFrom start: Date) async throws -> (workouts: [TrainingHealthWorkout], anchor: Data?) {
        let running = HKQuery.predicateForWorkouts(with: .running)
        let recent = HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [running, recent])
        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.workout(predicate)],
            anchor: anchor.flatMap(Self.unarchive)
        )
        let result = try await descriptor.result(for: store)
        // Deleted workouts are ignored: a run deleted in Health stays in Pozzy until deleted there.
        let workouts = result.addedSamples
            .map(Self.workout)
            .sorted { $0.start < $1.start }
        return (workouts, Self.archive(result.newAnchor))
    }

    private static func workout(_ workout: HKWorkout) -> TrainingHealthWorkout {
        let distance = workout.statistics(for: distanceType)?.sumQuantity() ?? workout.totalDistance
        let bpm = HKUnit.count().unitDivided(by: .minute())
        return TrainingHealthWorkout(
            id: workout.uuid,
            start: workout.startDate,
            duration: workout.duration,
            distance: distance?.doubleValue(for: .meter()),
            averageHeartRate: workout.statistics(for: heartRateType)?.averageQuantity()?.doubleValue(for: bpm)
        )
    }

    private static func archive(_ anchor: HKQueryAnchor) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
    }

    private static func unarchive(_ data: Data) -> HKQueryAnchor? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }
}

// MARK: - Fake

#if DEBUG
/// Workouts from the launch environment, for UI tests and the Simulator (which has no Strava).
/// `POZZY_FAKE_HEALTH_RUNS` is a JSON list of
/// `{"id": "fake-1", "minutes_ago": 180, "distance_m": 5100, "duration_s": 1830, "avg_hr": 151}`;
/// `started_at` (ISO 8601) may replace `minutes_ago`, and `id` becomes a stable UUID. Access
/// needs no sheet. The anchor is the list of ids already handed out, so a second import brings
/// only what is new, as HealthKit's anchor does.
final class TrainingFakeRunSource: TrainingRunSource {
    private nonisolated struct Item: Decodable {
        var id: String
        var minutesAgo: Double?
        var startedAt: String?
        var distanceM: Double?
        var durationS: Double
        var avgHr: Double?
    }

    private let workouts: [TrainingHealthWorkout]

    init(json: String, now: Date = .now) {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let items = (try? decoder.decode([Item].self, from: Data(json.utf8))) ?? []
        workouts = items.map { item in
            let start = item.startedAt.flatMap(APIDate.parse) ?? now.addingTimeInterval(-60 * (item.minutesAgo ?? 60))
            return TrainingHealthWorkout(
                id: UUID(uuidString: item.id) ?? Self.uuid(for: item.id),
                start: start,
                duration: item.durationS,
                distance: item.distanceM,
                averageHeartRate: item.avgHr
            )
        }
    }

    var isAvailable: Bool { true }

    func requestAccess() async throws {}

    func workouts(after anchor: Data?, startingFrom start: Date) async throws -> (workouts: [TrainingHealthWorkout], anchor: Data?) {
        let seen = Set(anchor.flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
        let fresh = workouts.filter { !seen.contains($0.id.uuidString) && $0.start >= start }.sorted { $0.start < $1.start }
        let all = seen.union(workouts.map(\.id.uuidString))
        return (fresh, try? JSONEncoder().encode(all.sorted()))
    }

    /// A readable test id ("fake-1") as the same UUID every launch.
    private static func uuid(for text: String) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        for (index, byte) in text.utf8.enumerated() {
            bytes[index % 16] = bytes[index % 16] &* 31 &+ byte
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
#endif
