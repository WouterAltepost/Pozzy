import SwiftUI

// MARK: - Locked In card

/// Once on Locked In, until connected or closed: import runs from Apple Health instead of
/// typing them in.
struct TrainingHealthConnectCard: View {
    let busy: Bool
    let onConnect: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                TrainingHealthMark(size: 36)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import your runs from Apple Health")
                        .font(.headline)
                    Text("Runs Strava saves to Health come in by themselves. You add effort and knee pain.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.secondary.opacity(0.12), in: .circle)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Dismiss")
                .accessibilityIdentifier("training-health-dismiss")
            }
            Button(action: onConnect) {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(.white) }
                    Text("Connect Apple Health")
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(AppModule.training.color)
            .disabled(busy)
            .accessibilityIdentifier("training-health-connect")
        }
        .padding(.vertical, 6)
    }
}

/// Apple Health's look: a pink heart on a white tile with a hairline, so it reads as Health
/// in light and dark mode.
struct TrainingHealthMark: View {
    var size: CGFloat = 29

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(Color.white)
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.08))
            }
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: "heart.fill")
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.pink)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Today card

/// A run to rate on Today: the day and distance, then time, pace and the session it counted for.
struct TrainingRateRow: View {
    let run: TrainingRun

    var body: some View {
        HStack(spacing: 12) {
            TrainingKindTile(kind: .run, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                // The heart inside the text, so it stays at the end of the line when it wraps.
                Text("\(TrainingFormat.day(run.date)) · \(TrainingFormat.km(run.distanceM)) \(Text(Image(systemName: "heart.fill")).font(.caption).foregroundStyle(.pink))")
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                Text(TrainingFormat.rateLine(run))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(TrainingFormat.day(run.date)), \(TrainingFormat.km(run.distanceM)), from Apple Health, \(TrainingFormat.rateLine(run))")
        .accessibilityHint("Add effort and knee pain")
    }
}

/// Effort, knee pain and a note on an imported run (Health has neither number). Knee pain
/// drives the knee hints on the next longer run.
struct TrainingRateSheet: View {
    let run: TrainingRun
    let onRated: (TrainingRun) -> Void

    @Environment(TrainingHealthStore.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var effort: Int?
    @State private var knee: Int?
    @State private var note = ""
    @State private var busy = false
    @State private var toast: ToastMessage?
    @State private var saved = 0

    private var canSave: Bool { (effort != nil || knee != nil) && !busy }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Distance", value: TrainingFormat.km(run.distanceM))
                    LabeledContent("Time", value: TrainingFormat.duration(run.durationS))
                    LabeledContent("Pace", value: TrainingFormat.pace(run.paceSPerKm))
                    if let hr = run.avgHr {
                        LabeledContent("Average heart rate", value: "\(hr) bpm")
                    }
                } header: {
                    Text("\(TrainingFormat.day(run.date)) · \(run.sessionTitle ?? "Extra run")")
                } footer: {
                    Text("From Apple Health.")
                }
                .monospacedDigit()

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
                }
            }
            .navigationTitle("Rate your run")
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
            effort = run.effort
            knee = run.kneePain
            note = run.note ?? ""
        }
    }

    private func save() {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        // An empty note is sent only to clear one that was there.
        let body = TrainingRateBody(effort: effort, kneePain: knee, note: trimmed.isEmpty ? (run.note == nil ? nil : "") : trimmed)
        busy = true
        Task {
            defer { busy = false }
            do {
                let updated = try await health.rate(run, body)
                saved += 1
                onRated(updated)
                dismiss()
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}

// MARK: - Settings

/// The Apple Health rows in Settings: the switch (asking for access when turned on), the last
/// import and Import now. iOS never tells an app that reading was denied, so the footer says
/// where to look when nothing comes in.
struct TrainingHealthSettingsSection: View {
    let onMessage: (ToastMessage) -> Void

    @Environment(TrainingHealthStore.self) private var health
    @State private var connecting = false

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { health.isEnabled || connecting }, set: toggle)) {
                Label {
                    Text("Import runs")
                } icon: {
                    TrainingHealthMark()
                }
            }
            .disabled(connecting || !health.isAvailable)
            .accessibilityIdentifier("training-health-toggle")

            LabeledContent("Last import") {
                Text(lastImport)
                    .foregroundStyle(.secondary)
            }
            if let summary = health.lastSummary {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(health.lastFailed ? Color.red : Color.secondary)
                    .accessibilityIdentifier("training-health-summary")
            }
            Button {
                importNow()
            } label: {
                HStack {
                    Text("Import now")
                    Spacer()
                    if health.isImporting { ProgressView() }
                }
            }
            .disabled(!health.isEnabled || health.isImporting)
            .accessibilityIdentifier("training-health-import")
        } header: {
            Text("Apple Health")
        } footer: {
            Text(footer)
        }
    }

    private var lastImport: String {
        guard let date = health.lastImportAt else { return "Never" }
        return SettingsFormat.when(date)
    }

    private var footer: String {
        if !health.isAvailable { return "Apple Health is not available on this device." }
        return "Pozzy reads running workouts (Strava writes them to Health) when the app opens, on pull to refresh and with Import now. If no runs come in, check Settings > Health > Data Access & Devices > Pozzy: iOS never tells an app that reading was turned off."
    }

    private func toggle(_ on: Bool) {
        if on {
            connecting = true
            Task {
                let response = await health.connect()
                connecting = false
                if let response, response.newRuns.isEmpty {
                    onMessage(ToastMessage(text: "Apple Health connected. \(TrainingFormat.importSummary(response))"))
                } else if response == nil, health.lastFailed, let summary = health.lastSummary {
                    onMessage(ToastMessage(text: summary, isError: true))
                }
            }
        } else {
            health.disconnect()
        }
    }

    private func importNow() {
        Task {
            let response = await health.importRuns()
            if let response, response.newRuns.isEmpty {
                onMessage(ToastMessage(text: TrainingFormat.importSummary(response)))
            } else if response == nil, health.lastFailed, let summary = health.lastSummary {
                onMessage(ToastMessage(text: summary, isError: true))
            }
        }
    }
}

// MARK: - Toasts

/// Shows what an Apple Health import brought as a toast on this screen, when this screen is the
/// one on top as the import lands (or appears within seconds of it).
private struct TrainingHealthToasts: ViewModifier {
    @Binding var toast: ToastMessage?

    @Environment(TrainingHealthStore.self) private var health
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                visible = true
                show()
            }
            .onDisappear { visible = false }
            .onChange(of: health.announcement) { show() }
    }

    private func show() {
        guard visible, let announcement = health.takeAnnouncement() else { return }
        toast = .long(announcement.text, isError: announcement.hasWarnings)
    }
}

extension View {
    func trainingHealthToasts(_ toast: Binding<ToastMessage?>) -> some View {
        modifier(TrainingHealthToasts(toast: toast))
    }
}
