import SwiftUI

/// Log a run against a session: date, distance, time, effort, knee pain and a note. The API
/// links it, moves the session to the run's date when they differ and ticks the habit. Shared
/// by the Locked In page and the habit check-in on Today, so it posts the run itself.
struct TrainingRunLogSheet: View {
    let target: TrainingRunTarget
    let onLogged: (TrainingRun) -> Void

    @Environment(API.self) private var api
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now
    @State private var distance = ""
    @State private var time = ""
    @State private var effort: Int?
    @State private var knee: Int?
    @State private var note = ""
    @State private var busy = false
    @State private var toast: ToastMessage?
    @State private var saved = 0
    @FocusState private var focus: Field?

    private enum Field: Hashable { case distance, time, note }

    private var metres: Int? { TrainingFormat.metres(fromKm: distance) }
    private var seconds: Int? { TrainingFormat.seconds(fromDuration: time) }
    private var canSave: Bool { metres != nil && seconds != nil && !busy }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                        .environment(\.timeZone, Calendar.pozzy.timeZone)
                    LabeledContent("Distance") {
                        HStack(spacing: 4) {
                            TextField(target.targetDistanceM.map { TrainingFormat.number(Double($0) / 1000) } ?? "0", text: $distance)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .focused($focus, equals: .distance)
                                .accessibilityIdentifier("run-distance")
                            Text("km").foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Time") {
                        TextField("mm:ss", text: $time)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .time)
                            .submitLabel(.done)
                            .accessibilityIdentifier("run-time")
                    }
                } header: {
                    Text(target.title)
                } footer: {
                    Text(readback)
                }

                Section {
                    TrainingScaleRow(title: "Effort", range: 1...10, value: $effort, low: "Easy", high: "All out")
                }

                Section {
                    TrainingScaleRow(title: "Knee pain", range: 0...10, value: $knee, low: "None", high: "Worst", warnFrom: 4)
                } footer: {
                    Text("At most 3 during a run and no worse the next morning. From 4 Pozzy suggests holding the distance next week.")
                }

                Section("Note") {
                    TextField("Optional", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                        .focused($focus, equals: .note)
                }
            }
            .navigationTitle("Log run")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) { save() }
                        .disabled(!canSave)
                }
            }
            .disabled(busy)
            .toast($toast)
        }
        .sensoryFeedback(.success, trigger: saved)
        .onAppear {
            // The session's day, unless that is still ahead: a run is logged after it happened.
            date = min(target.date, Day.today()).date
            focus = .distance
        }
    }

    /// What the two fields read as, so a typo shows before Save.
    private var readback: String {
        switch (metres, seconds) {
        case let (m?, s?):
            return "\(TrainingFormat.km(m)) in \(TrainingFormat.duration(s)) · \(TrainingFormat.pace(Int((Double(s) / (Double(m) / 1000)).rounded())))"
        case (_, nil) where !time.isEmpty:
            return "Time as minutes and seconds (25:30) or h:mm:ss (1:52:10)."
        default:
            if let target = target.targetDistanceM { return "Planned: \(TrainingFormat.km(target)) on \(TrainingFormat.day(self.target.date))." }
            return "Time as minutes and seconds (25:30) or h:mm:ss (1:52:10)."
        }
    }

    private func save() {
        guard let metres, let seconds else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = TrainingRunBody(
            date: Day(date).iso, distanceM: metres, durationS: seconds,
            effort: effort, kneePain: knee, note: trimmed.isEmpty ? nil : trimmed, sessionId: target.sessionID
        )
        busy = true
        Task {
            defer { busy = false }
            do {
                let run: TrainingRun = try await api.send(.post, "/api/training/runs", body: body)
                saved += 1
                onLogged(run)
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}

/// A 0 or 1 to 10 scale as a row of numbers; tap the chosen one again to clear it. Values from
/// `warnFrom` on turn orange when chosen (the knee rule).
struct TrainingScaleRow: View {
    let title: String
    let range: ClosedRange<Int>
    @Binding var value: Int?
    let low: String
    let high: String
    var warnFrom: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.body.weight(.medium))
                Spacer()
                if let value {
                    Text("\(value) of \(range.upperBound)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            HStack(spacing: 4) {
                ForEach(Array(range), id: \.self) { n in
                    Button {
                        value = value == n ? nil : n
                    } label: {
                        Text("\(n)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(value == n ? tint(n) : Color.secondary.opacity(0.12), in: .capsule)
                            .foregroundStyle(value == n ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) \(n)")
                    .accessibilityAddTraits(value == n ? .isSelected : [])
                }
            }
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: value)
    }

    private func tint(_ n: Int) -> Color {
        if let warnFrom, n >= warnFrom { return .orange }
        return .accentColor
    }
}
