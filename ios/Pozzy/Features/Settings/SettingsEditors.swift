import SwiftUI

// The settings screens with a draft and Save in the navigation bar: working window, hour
// targets, tasks and planning, rules, and the AI switches. Each saves only its own keys.

/// Saves a draft through the store with the shared toast and haptic. Answers whether it saved.
@MainActor
private func settingsCommit(_ work: () async throws -> Void, saving: Binding<Bool>, toast: Binding<ToastMessage?>) async -> Bool {
    saving.wrappedValue = true
    defer { saving.wrappedValue = false }
    do {
        try await work()
        toast.wrappedValue = ToastMessage(text: "Settings saved.")
        return true
    } catch is CancellationError {
        return false
    } catch APIError.signedOut {
        return false
    } catch {
        toast.wrappedValue = ToastMessage(text: error.localizedDescription, isError: true)
        return false
    }
}

// MARK: - Working window

struct SettingsWorkingWindowView: View {
    struct Draft: Equatable {
        var days: Set<Int>
        var start: String
        var end: String
        var timezone: String
        var briefingTime: String
    }

    let store: SettingsStore
    @State private var draft = Draft(days: [], start: "08:00", end: "18:00", timezone: "Europe/Amsterdam", briefingTime: "07:00")
    @State private var saved: Draft?
    @State private var saving = false
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0

    var body: some View {
        Form {
            Section {
                HStack(spacing: 0) {
                    ForEach(1...7, id: \.self) { day in
                        dayToggle(day)
                        if day < 7 { Spacer(minLength: 4) }
                    }
                }
                .padding(.vertical, 4)
                DatePicker("Start", selection: timeBinding(\.start), displayedComponents: .hourAndMinute)
                DatePicker("End", selection: timeBinding(\.end), displayedComponents: .hourAndMinute)
            } header: {
                Text("Working days and hours")
            } footer: {
                if draft.end <= draft.start {
                    Text("The end is not after the start, so no free slots fit in the window.")
                        .foregroundStyle(.orange)
                } else {
                    Text("Pozzy only suggests and plans slots inside this window.")
                }
            }

            Section {
                DatePicker("Briefing time", selection: timeBinding(\.briefingTime), displayedComponents: .hourAndMinute)
                LabeledContent("Timezone") {
                    TextField("Europe/Amsterdam", text: $draft.timezone)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("The daily briefing is written at this time.")
            }
        }
        .navigationTitle("Working window")
        .navigationBarTitleDisplayMode(.inline)
        .settingsEditing(dirty: saved != nil && draft != saved, saving: saving, save: save)
        .toast($toast)
        .sensoryFeedback(.selection, trigger: tapTrigger)
        .onAppear(perform: fill)
    }

    private func dayToggle(_ day: Int) -> some View {
        let on = draft.days.contains(day)
        return Button {
            tapTrigger += 1
            if on { draft.days.remove(day) } else { draft.days.insert(day) }
        } label: {
            Text(SettingsFormat.weekdays[day - 1].prefix(1))
                .font(.subheadline.weight(.semibold))
                .frame(width: 38, height: 38)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(SettingsFormat.weekdayNames[day - 1])
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func timeBinding(_ key: WritableKeyPath<Draft, String>) -> Binding<Date> {
        Binding(
            get: { SettingsFormat.date(fromTime: draft[keyPath: key]) },
            set: { draft[keyPath: key] = SettingsFormat.time(from: $0) }
        )
    }

    private func fill() {
        guard saved == nil, let values = store.values else { return }
        let window = values.workingWindow ?? SettingsWorkingWindow(days: [1, 2, 3, 4, 5], start: "08:00", end: "18:00")
        draft = Draft(days: Set(window.days), start: window.start, end: window.end, timezone: values.timezone ?? "Europe/Amsterdam", briefingTime: values.briefingTime ?? "07:00")
        saved = draft
    }

    private func save() {
        let draft = self.draft
        Task {
            let body = SettingsWorkingWindowBody(
                workingWindow: SettingsWorkingWindow(days: draft.days.sorted(), start: draft.start, end: draft.end),
                timezone: draft.timezone.trimmingCharacters(in: .whitespaces),
                briefingTime: draft.briefingTime
            )
            if await settingsCommit({ try await store.save(body) }, saving: $saving, toast: $toast) {
                saved = draft
            }
        }
    }
}

// MARK: - Hour targets

struct SettingsHourTargetsView: View {
    let store: SettingsStore
    @Environment(AreasStore.self) private var areas
    @State private var draft: [String: String] = [:]
    @State private var saved: [String: String]?
    @State private var saving = false
    @State private var toast: ToastMessage?

    var body: some View {
        Form {
            Section {
                ForEach(areas.areas) { area in
                    LabeledContent {
                        HStack(spacing: 4) {
                            TextField("None", text: binding(area.name))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .accessibilityLabel("\(area.name) hours per week")
                            Text("h")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: 120)
                    } label: {
                        AreaLabel(name: area.name, color: areas.color(area.id))
                            .font(.body)
                            .foregroundStyle(.primary)
                    }
                }
            } footer: {
                Text("Hours per week. Leave empty for no target. Hours shows the bars against these.")
            }
        }
        .navigationTitle("Hour targets")
        .navigationBarTitleDisplayMode(.inline)
        .settingsEditing(dirty: saved != nil && normalized(draft) != normalized(saved ?? [:]), saving: saving, save: save)
        .toast($toast)
        .onAppear(perform: fill)
        .onChange(of: areas.areas) { fill() }
    }

    private func binding(_ name: String) -> Binding<String> {
        Binding(get: { draft[name] ?? "" }, set: { draft[name] = $0 })
    }

    /// Typed text compared as numbers, so "16" and "16.0" are the same target.
    private func normalized(_ texts: [String: String]) -> [String: Double] {
        texts.compactMapValues { SettingsFormat.parse($0) }.filter { $0.value > 0 }
    }

    private func fill() {
        guard saved == nil, let values = store.values, !areas.areas.isEmpty else { return }
        var texts: [String: String] = [:]
        for area in areas.areas {
            if let minutes = values.hourTargets[area.name], minutes > 0 {
                texts[area.name] = SettingsFormat.number((minutes / 60 * 10).rounded() / 10)
            }
        }
        draft = texts
        saved = texts
    }

    private func save() {
        let targets = normalized(draft).mapValues { Int(($0 * 60).rounded()) }
        if draft.values.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty && SettingsFormat.parse($0) == nil }) {
            toast = ToastMessage(text: "Use a number of hours, like 16 or 7.5.", isError: true)
            return
        }
        let draft = self.draft
        Task {
            if await settingsCommit({ try await store.save(SettingsHourTargetsBody(hourTargets: targets)) }, saving: $saving, toast: $toast) {
                saved = draft
            }
        }
    }
}

// MARK: - Tasks and planning

struct SettingsPlanningView: View {
    struct Draft: Equatable {
        var urgentDays = 3
        var taskMinutes = 60
        var lookahead = 7
        var buffer = 0
        var dosCount = 3
    }

    let store: SettingsStore
    @State private var draft = Draft()
    @State private var saved: Draft?
    @State private var saving = false
    @State private var toast: ToastMessage?

    var body: some View {
        Form {
            Section {
                Stepper(value: $draft.urgentDays, in: 0...30) {
                    LabeledContent("Urgent when due within", value: SettingsFormat.count(draft.urgentDays, "day"))
                }
                Stepper(value: $draft.taskMinutes, in: 5...480, step: 5) {
                    LabeledContent("Default task length", value: "\(draft.taskMinutes) min")
                }
                Stepper(value: $draft.lookahead, in: 1...30) {
                    LabeledContent("Slot lookahead", value: SettingsFormat.count(draft.lookahead, "day"))
                }
            } footer: {
                Text("A task due within the urgent window counts as urgent. New tasks get the default length; slot suggestions look this many days ahead.")
            }
            Section {
                Stepper(value: $draft.buffer, in: 0...240, step: 5) {
                    LabeledContent("Buffer around events", value: "\(draft.buffer) min")
                }
            } footer: {
                Text("Kept free before and after every calendar event when Pozzy plans or suggests a slot.")
            }
            Section {
                Stepper(value: $draft.dosCount, in: 1...10) {
                    LabeledContent("Do's per day", value: "\(draft.dosCount)")
                }
            }
        }
        .monospacedDigit()
        .navigationTitle("Tasks and planning")
        .navigationBarTitleDisplayMode(.inline)
        .settingsEditing(dirty: saved != nil && draft != saved, saving: saving, save: save)
        .toast($toast)
        .onAppear(perform: fill)
    }

    private func fill() {
        guard saved == nil, let values = store.values else { return }
        draft = Draft(
            urgentDays: values.deadlineUrgentDays ?? 3,
            taskMinutes: values.defaultTaskMinutes ?? 60,
            lookahead: values.slotLookaheadDays ?? 7,
            buffer: values.planBufferMinutes ?? 0,
            dosCount: values.threeDosCount ?? 3
        )
        saved = draft
    }

    private func save() {
        let draft = self.draft
        let body = SettingsPlanningBody(
            deadlineUrgentDays: draft.urgentDays,
            defaultTaskMinutes: draft.taskMinutes,
            slotLookaheadDays: draft.lookahead,
            planBufferMinutes: draft.buffer,
            threeDosCount: draft.dosCount
        )
        Task {
            if await settingsCommit({ try await store.save(body) }, saving: $saving, toast: $toast) {
                saved = draft
            }
        }
    }
}

// MARK: - Rules for Pozzy

struct SettingsRulesView: View {
    struct Draft: Equatable {
        var rules = ""
        var context = ""
    }

    let store: SettingsStore
    @State private var draft = Draft()
    @State private var saved: Draft?
    @State private var saving = false
    @State private var toast: ToastMessage?

    var body: some View {
        Form {
            Section {
                TextField("Never plan anything before 09:00; I add early things myself.", text: $draft.rules, axis: .vertical)
                    .lineLimit(5...14)
                    .accessibilityLabel("Rules, one per line")
            } header: {
                Text("Rules, one per line")
            } footer: {
                Text("Read by every AI feature: planning, briefing, do suggestions, capture, the review. They outrank the feature instructions; when a rule makes a suggestion impossible, Pozzy leaves it out and says why.")
            }
            Section {
                TextField("Student in Amsterdam, building Pozzy on the side.", text: $draft.context, axis: .vertical)
                    .lineLimit(3...10)
                    .accessibilityLabel("About you")
            } header: {
                Text("About you")
            } footer: {
                Text("Standing context Pozzy should know: where you are, how you work, what matters this period.")
            }
        }
        .navigationTitle("Rules for Pozzy")
        .navigationBarTitleDisplayMode(.inline)
        .settingsEditing(dirty: saved != nil && draft != saved, saving: saving, save: save)
        .toast($toast)
        .onAppear(perform: fill)
    }

    private func fill() {
        guard saved == nil, let values = store.values else { return }
        draft = Draft(rules: values.aiRules.joined(separator: "\n"), context: values.aiContext)
        saved = draft
    }

    private func save() {
        let draft = self.draft
        let rules = draft.rules.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let body = SettingsRulesBody(aiRules: rules, aiContext: draft.context.trimmingCharacters(in: .whitespacesAndNewlines))
        Task {
            if await settingsCommit({ try await store.save(body) }, saving: $saving, toast: $toast) {
                saved = draft
            }
        }
    }
}

// MARK: - AI features and budget

struct SettingsAIView: View {
    /// The kill switches in the web app's order, with its labels.
    static let features: [(key: String, label: String)] = [
        ("mail_classify", "Email classification"),
        ("briefing", "Daily briefing"),
        ("scheduling", "Slot ranking"),
        ("three_dos", "Three do suggestions"),
        ("capture", "Quick capture parsing"),
        ("weekly_report", "Weekly report text"),
    ]

    /// Switches of features that are gone; stored settings may still hold them.
    static let retired: Set<String> = ["weekly_review"]

    struct Draft: Equatable {
        var enabled: [String: Bool] = [:]
        var budget = ""
    }

    let store: SettingsStore
    @State private var draft = Draft()
    @State private var saved: Draft?
    @State private var saving = false
    @State private var toast: ToastMessage?

    /// The web app's switches first, then any the API added later.
    private var keys: [(key: String, label: String)] {
        let known = Set(Self.features.map(\.key))
        let extra = draft.enabled.keys.filter { !known.contains($0) && !Self.retired.contains($0) }.sorted().map { ($0, SettingsFormat.jobName($0)) }
        return Self.features + extra
    }

    var body: some View {
        Form {
            Section {
                ForEach(keys, id: \.key) { feature in
                    Toggle(feature.label, isOn: Binding(
                        get: { draft.enabled[feature.key] ?? true },
                        set: { draft.enabled[feature.key] = $0 }
                    ))
                }
            } header: {
                Text("Kill switches")
            } footer: {
                Text("Off means the deterministic fallback, no Anthropic call.")
            }
            Section {
                LabeledContent("Monthly budget") {
                    HStack(spacing: 2) {
                        Text("$").foregroundStyle(.secondary)
                        TextField("10", text: $draft.budget)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 90)
                            .accessibilityLabel("Monthly budget in dollars")
                    }
                }
            } footer: {
                Text("This month's spend is shown against it on the Overview. Nothing stops at the budget; the switches above do.")
            }
        }
        .navigationTitle("AI features")
        .navigationBarTitleDisplayMode(.inline)
        .settingsEditing(dirty: saved != nil && draft != saved, saving: saving, save: save)
        .toast($toast)
        .sensoryFeedback(.selection, trigger: draft.enabled)
        .onAppear(perform: fill)
    }

    private func fill() {
        guard saved == nil, let values = store.values else { return }
        draft = Draft(enabled: store.aiEnabled, budget: SettingsFormat.number(values.aiMonthlyBudgetUsd ?? 10))
        saved = draft
    }

    private func save() {
        guard let budget = SettingsFormat.parse(draft.budget), budget >= 0 else {
            toast = ToastMessage(text: "Use an amount in dollars, like 10 or 7.50.", isError: true)
            return
        }
        let draft = self.draft
        Task {
            if await settingsCommit({ try await store.save(SettingsAIBody(aiEnabled: draft.enabled, aiMonthlyBudgetUsd: budget)) }, saving: $saving, toast: $toast) {
                saved = draft
            }
        }
    }
}
