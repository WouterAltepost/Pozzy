import SwiftUI

/// Settings, pushed from More: the web Settings cards as iOS Settings rows, each opening its own
/// screen. The row values summarise what is set, so most checks need no tap. The theme toggle
/// is left out (the app follows the system), and so is Web Push (see the footer).
struct SettingsRootView: View {
    var body: some View {
        StoreHost(SettingsStore.init) { store in
            SettingsScreen(store: store)
        }
        .navigationTitle("Settings")
    }
}

private struct SettingsScreen: View {
    let store: SettingsStore
    @Environment(AreasStore.self) private var areas
    @State private var toast: ToastMessage?

    var body: some View {
        content
            .task {
                if store.values == nil { await store.load() }
            }
            .toast($toast)
            .trainingHealthToasts($toast)
    }

    @ViewBuilder
    private var content: some View {
        if let values = store.values {
            list(values)
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load settings", message: error, retry: store.load)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(_ values: SettingsValues) -> some View {
        List {
            Section("Planning") {
                NavigationLink {
                    SettingsWorkingWindowView(store: store)
                } label: {
                    SettingsRowLabel(title: "Working window", symbol: "clock.fill", color: .blue, value: SettingsFormat.window(values.workingWindow))
                }
                NavigationLink {
                    SettingsHourTargetsView(store: store)
                } label: {
                    SettingsRowLabel(title: "Hour targets", symbol: "chart.bar.fill", color: .indigo, value: targetsSummary(values))
                }
                NavigationLink {
                    SettingsPlanningView(store: store)
                } label: {
                    SettingsRowLabel(title: "Tasks and planning", symbol: "checklist", color: .green, value: "")
                }
                NavigationLink {
                    SettingsRulesView(store: store)
                } label: {
                    SettingsRowLabel(title: "Rules for Pozzy", symbol: "text.quote", color: .orange, value: values.aiRules.isEmpty ? "None" : SettingsFormat.count(values.aiRules.count, "rule"))
                }
            }

            Section("AI") {
                NavigationLink {
                    SettingsAIView(store: store)
                } label: {
                    let switches = store.aiEnabled
                    SettingsRowLabel(title: "AI features", symbol: "sparkles", color: .purple, value: "\(switches.values.filter { $0 }.count) of \(switches.count) on")
                }
                NavigationLink {
                    SettingsSpendView()
                } label: {
                    SettingsRowLabel(title: "AI spend", symbol: "dollarsign", color: .teal, value: spendSummary)
                }
            }

            Section("Integrations") {
                NavigationLink {
                    SettingsCalendarView(store: store)
                } label: {
                    SettingsRowLabel(title: "iCloud calendar", symbol: "calendar", color: .red, value: calendarSummary, warning: store.calendarAccount?.lastSyncError != nil)
                }
                NavigationLink {
                    SettingsMailView(store: store)
                } label: {
                    SettingsRowLabel(title: "Mail accounts", symbol: "envelope.fill", color: .cyan, value: mailSummary, warning: store.mailAccounts?.contains { $0.enabled && $0.lastError != nil } == true)
                }
            }

            TrainingHealthSettingsSection { message in toast = message }

            Section {
                NavigationLink {
                    SettingsJobsView(store: store)
                } label: {
                    SettingsRowLabel(title: "Background jobs", symbol: "gearshape.2.fill", color: .gray, value: jobsSummary, warning: latestFailures > 0)
                }
            } footer: {
                Text("Habit reminders on iPhone come with push notifications in a later build.")
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    // MARK: - Row values

    private func targetsSummary(_ values: SettingsValues) -> String {
        let parts = areas.areas.compactMap { area -> String? in
            guard let minutes = values.hourTargets[area.name], minutes > 0 else { return nil }
            return "\(area.name) \(SettingsFormat.hours(minutes))"
        }
        if parts.isEmpty { return values.hourTargets.isEmpty ? "None" : SettingsFormat.count(values.hourTargets.count, "target") }
        return parts.count > 2 ? SettingsFormat.count(parts.count, "target") : parts.joined(separator: ", ")
    }

    private var spendSummary: String {
        guard let spend = store.spend else { return "" }
        let budget = spend.budgetUsd.map { " of \(SettingsFormat.usd($0))" } ?? ""
        return "\(SettingsFormat.usd(spend.month.cost))\(budget)"
    }

    private var calendarSummary: String {
        if store.calendarError != nil { return "Unavailable" }
        guard store.calendarLoaded else { return "" }
        guard let account = store.calendarAccount else { return "Not configured" }
        if account.lastSyncError != nil { return "Sync error" }
        if !account.enabled { return "Off" }
        return account.lastSyncedAt.map { "Synced \(SettingsFormat.when($0))" } ?? "Never synced"
    }

    private var mailSummary: String {
        if store.mailError != nil { return "Unavailable" }
        guard let accounts = store.mailAccounts else { return "" }
        if accounts.isEmpty { return "None" }
        let failing = accounts.filter { $0.enabled && $0.lastError != nil }.count
        if failing > 0 { return "\(failing) failing" }
        return SettingsFormat.count(accounts.filter(\.enabled).count, "account") + " on"
    }

    /// Failures among the latest run of each job: an old failure that has since passed is no news.
    private var latestFailures: Int {
        var seen = Set<String>()
        var failed = 0
        for run in store.jobRuns ?? [] where !seen.contains(run.name) {
            seen.insert(run.name)
            if run.ok == false { failed += 1 }
        }
        return failed
    }

    private var jobsSummary: String {
        if store.jobRunsError != nil { return "Unavailable" }
        guard let runs = store.jobRuns else { return "" }
        if runs.isEmpty { return "No runs yet" }
        return latestFailures > 0 ? "\(latestFailures) failing" : "All OK"
    }
}

/// A Settings app row: coloured symbol tile, title, and the current value in grey on the right.
struct SettingsRowLabel: View {
    let title: String
    let symbol: String
    let color: Color
    let value: String
    var warning = false

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                if warning {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                        .accessibilityLabel("Needs attention")
                }
                Text(value)
                    .lineLimit(1)
                    .foregroundStyle(warning ? Color.red : Color.secondary)
            }
        } label: {
            Label {
                Text(title)
                    .lineLimit(1)
            } icon: {
                SymbolTile(symbol: symbol, color: color)
            }
        }
    }
}

/// Save in the navigation bar for a settings screen with a draft. While there are unsaved
/// changes Back becomes Cancel, so a swipe cannot drop them silently.
struct SettingsEditing: ViewModifier {
    let dirty: Bool
    let saving: Bool
    let save: () -> Void

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(dirty || saving)
            .toolbar {
                if dirty {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", role: .cancel) { dismiss() }
                            .disabled(saving)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save", role: .confirm, action: save)
                            .disabled(!dirty)
                    }
                }
            }
            .interactiveDismissDisabled(dirty)
    }
}

extension View {
    func settingsEditing(dirty: Bool, saving: Bool, save: @escaping () -> Void) -> some View {
        modifier(SettingsEditing(dirty: dirty, saving: saving, save: save))
    }
}
