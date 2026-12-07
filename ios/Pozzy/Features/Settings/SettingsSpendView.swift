import SwiftUI

/// AI spend from `ai_calls`: this month against the budget, today, the last seven days, cost per
/// feature and model, and the recent calls with their errors. Pushed from Settings and from the
/// Overview's AI spend section, so it loads its own data.
struct SettingsSpendView: View {
    var body: some View {
        StoreHost(SettingsSpendStore.init) { store in
            SettingsSpendScreen(store: store)
        }
        .navigationTitle("AI spend")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SettingsSpendScreen: View {
    let store: SettingsSpendStore

    var body: some View {
        content
            .task {
                if store.spend == nil { await store.load() }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let spend = store.spend {
            list(spend)
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load AI spend", message: error, retry: store.load)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(_ spend: SettingsSpend) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(SettingsFormat.usd(spend.month.cost))
                            .font(.largeTitle.weight(.bold))
                            .monospacedDigit()
                        Text(spend.budgetUsd.map { "of \(SettingsFormat.usd($0)) this month" } ?? "this month")
                            .foregroundStyle(.secondary)
                    }
                    if let budget = spend.budgetUsd, budget > 0 {
                        let fraction = min(1, spend.month.cost / budget)
                        ProgressView(value: fraction)
                            .tint(fraction >= 0.8 ? .orange : .accentColor)
                            .accessibilityLabel("\(Int(fraction * 100)) percent of the monthly budget")
                    }
                    SettingsSpendBars(days: spend.last7Days)
                }
                .padding(.vertical, 6)
                LabeledContent("Today", value: SettingsFormat.usd(spend.todayCost))
                LabeledContent("Calls this month", value: "\(spend.month.calls)")
                if spend.month.failed > 0 {
                    LabeledContent("Failed calls") {
                        Text("\(spend.month.failed)").foregroundStyle(.red)
                    }
                }
            }
            .monospacedDigit()

            Section("By feature") {
                if spend.month.byFeature.isEmpty {
                    Text("No AI calls this month.")
                        .foregroundStyle(.secondary)
                }
                ForEach(spend.month.byFeature, id: \.feature) { feature in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SettingsSpendNames.feature(feature.feature))
                            Text(SettingsFormat.count(feature.calls, "call") + (feature.failed > 0 ? ", \(feature.failed) failed" : "") + tokens(feature))
                                .font(.footnote)
                                .foregroundStyle(feature.failed > 0 ? .red : .secondary)
                        }
                        Spacer()
                        Text(SettingsFormat.usd(feature.cost))
                            .monospacedDigit()
                    }
                }
            }

            if !spend.month.byModel.isEmpty {
                Section("By model") {
                    ForEach(spend.month.byModel, id: \.model) { model in
                        LabeledContent {
                            Text(SettingsFormat.usd(model.cost)).monospacedDigit()
                        } label: {
                            Text(model.model)
                            Text(SettingsFormat.count(model.calls, "call"))
                        }
                    }
                }
            }

            if !spend.recent.isEmpty {
                Section("Recent calls") {
                    ForEach(spend.recent) { call in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(SettingsSpendNames.feature(call.feature))
                                    .foregroundStyle(call.ok ? Color.primary : Color.red)
                                Spacer()
                                Text(SettingsFormat.usd(call.cost))
                                    .monospacedDigit()
                            }
                            Text("\(call.model), \(call.inputTokens) in, \(call.outputTokens) out" + (call.createdAt.map { ", \(SettingsFormat.when($0))" } ?? ""))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            if let error = call.error {
                                Text(error)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                                    .lineLimit(4)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    private func tokens(_ feature: SettingsSpend.Feature) -> String {
        guard let input = feature.inputTokens, let output = feature.outputTokens, input + output > 0 else { return "" }
        return ", \(input + output) tokens"
    }
}

/// Seven columns, one per day, scaled to the most expensive day, with the day of the month.
struct SettingsSpendBars: View {
    let days: [SettingsSpend.DayCost]

    var body: some View {
        let top = max(0.0001, days.map(\.cost).max() ?? 0)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(days, id: \.date) { day in
                VStack(spacing: 4) {
                    Text(day.cost > 0 ? SettingsFormat.usd(day.cost) : "")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Color.accentColor.opacity(day.cost > 0 ? 0.75 : 0.2))
                        .frame(height: max(2, 44 * day.cost / top))
                        .frame(maxHeight: 44, alignment: .bottom)
                    Text("\(day.date.day)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days.map { "\($0.date.day): \(SettingsFormat.usd($0.cost))" }.joined(separator: ", "))
    }
}

/// Readable names for the `feature` column of `ai_calls`.
nonisolated enum SettingsSpendNames {
    static func feature(_ key: String) -> String {
        switch key {
        case "classify_emails", "mail_classify": "Email classification"
        case "daily_briefing", "briefing": "Daily briefing"
        case "briefing_reply": "Briefing replies"
        case "rank_slots", "scheduling": "Slot ranking"
        case "plan_week": "Week planning"
        case "plan_constraints": "Planning rules"
        case "suggest_dos", "three_dos": "Do suggestions"
        case "capture_parse", "capture": "Quick capture"
        case "weekly_review": "Weekly reflection"
        case "weekly_report": "Weekly report"
        case "smoke": "Connection test"
        default: SettingsFormat.jobName(key)
        }
    }
}
