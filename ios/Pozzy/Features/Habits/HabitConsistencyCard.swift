import Charts
import SwiftUI

/// How much of each habit's target was met, week by week. Leads with one number (this week so
/// far against last week), then one smooth line of the rate per finished week, then a grid with
/// a row per habit and a cell per week in one hue that deepens with completion. Tap a row to put
/// that habit in focus. Same reading as the web app's Consistency card.
nonisolated struct HabitConsistency: Sendable {
    struct Row: Identifiable, Sendable {
        let id: String
        let name: String
        let areaId: String?
        /// No target: rates are relative to the habit's own best week and stay out of the overall.
        let scaled: Bool
        let pct: [Double?]
        let text: [String?]
    }

    let weeks: [Day]
    let rows: [Row]
    let overall: [Double?]

    init(series: HabitSeries) {
        func round1(_ v: Double) -> String { HabitFormat.number(abs(v) >= 100 ? v.rounded() : (v * 10).rounded() / 10) }

        var built: [(row: Row, full: [Double?])] = []
        for item in series.series {
            let t = item.tracker
            let weekly = item.weekly
            var scaled = false
            var pct: [Double?]
            var text: [String?]
            switch t.type {
            case .dailyBool:
                pct = weekly.map { w in
                    guard w.started, let due = w.dueDays, due > 0 else { return nil }
                    return Double(w.metDays ?? 0) / Double(due) * 100
                }
                text = weekly.map { w in
                    guard let due = w.dueDays, due > 0 else { return "nothing due" }
                    return "\(w.metDays ?? 0) of \(due) due days"
                }
            case .weeklyCount:
                if let target = t.targetValue, target > 0 {
                    pct = weekly.map { $0.started ? $0.sum / target * 100 : nil }
                    text = weekly.map { "\(round1($0.sum)) of \(HabitFormat.number(target))" }
                } else {
                    scaled = true
                    let best = max(weekly.map(\.sum).max() ?? 0, 0)
                    let top = best > 0 ? best : 1
                    pct = weekly.map { $0.started ? $0.sum / top * 100 : nil }
                    text = weekly.map { round1($0.sum) }
                }
            case .numeric, .duration:
                let unit = t.unit.map { " " + $0 } ?? ""
                if t.targetPeriod == .day, let target = t.targetValue, target > 0 {
                    pct = weekly.map { w in
                        guard w.started else { return nil }
                        return w.count > 0 ? (w.avg ?? 0) / target * 100 : 0
                    }
                    text = weekly.map { w in
                        w.count > 0 ? "average \(round1(w.avg ?? 0))\(unit) of \(HabitFormat.number(target))\(unit)" : "nothing logged"
                    }
                } else {
                    scaled = true
                    let best = weekly.compactMap(\.avg).max() ?? 0
                    let top = best > 0 ? best : 1
                    pct = weekly.map { w in w.count > 0 ? (w.avg ?? 0) / top * 100 : nil }
                    text = weekly.map { w in w.count > 0 ? "average \(round1(w.avg ?? 0))\(unit)" : "nothing logged" }
                }
            }
            // The running week with nothing logged has not happened yet for a count or value habit.
            if t.type != .dailyBool, let last = weekly.indices.last, weekly[last].count == 0 { pct[last] = nil }
            built.append((Row(id: t.id, name: t.name, areaId: t.areaId, scaled: scaled, pct: pct, text: text), pct))
        }

        // Start at the first week any habit had begun, so a young set of habits fills the width.
        let count = series.series.first?.weekly.count ?? 0
        let first = (0..<count).first { i in built.contains { $0.full[i] != nil } } ?? max(0, count - 1)
        let allWeeks = series.series.first?.weekly.map(\.weekStart) ?? []
        weeks = Array(allWeeks.dropFirst(first))
        rows = built.map { item in
            Row(id: item.row.id, name: item.row.name, areaId: item.row.areaId, scaled: item.row.scaled,
                pct: Array(item.row.pct.dropFirst(first)), text: Array(item.row.text.dropFirst(first)))
        }
        // Overall per week: the mean of every habit with a target, each capped at 100%.
        let shownWeeks = weeks.count
        let targeted = rows.filter { !$0.scaled }
        overall = (0..<shownWeeks).map { i in
            let values = targeted.compactMap { $0.pct[i] }
            return values.isEmpty ? nil : values.reduce(0) { $0 + min(100, $1) } / Double(values.count)
        }
    }
}

struct HabitConsistencyCard: View {
    let store: HabitsStore
    let refreshKey: Int

    @AppStorage("pozzy.consistency.range") private var range = 12
    @AppStorage("pozzy.consistency.habit") private var focusID = "all"
    @Environment(AreasStore.self) private var areas
    @State private var data: HabitConsistency?
    @State private var error: String?

    private var focus: HabitConsistency.Row? { data?.rows.first { $0.id == focusID } }

    private var values: [Double?] {
        guard let data else { return [] }
        return focus?.pct ?? data.overall
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Range", selection: $range) {
                Text("4 weeks").tag(4)
                Text("8 weeks").tag(8)
                Text("12 weeks").tag(12)
            }
            .pickerStyle(.segmented)

            if let data, !data.weeks.isEmpty {
                hero
                trend(data)
                grid(data)
            } else if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .task(id: "\(range)-\(refreshKey)") { await load() }
    }

    private var hero: some View {
        let this = values.last ?? nil
        let last = values.count > 1 ? values[values.count - 2] : nil
        let delta = (this != nil && last != nil) ? Int(this!.rounded()) - Int(last!.rounded()) : nil
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(focus.map { "\($0.name), this week so far" } ?? "All habits, this week so far")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(this.map { "\(Int($0.rounded()))%" } ?? "-")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            Spacer()
            if let delta {
                Label("\(delta >= 0 ? "+" : "")\(delta) vs last week", systemImage: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(delta >= 0 ? .green : .orange)
            }
        }
    }

    /// The line over finished weeks only: the running week is not over yet.
    private func trend(_ data: HabitConsistency) -> some View {
        let finished = Array(zip(data.weeks, values).dropLast())
        let points = finished.compactMap { week, value in value.map { (week: week, value: min(150, $0)) } }
        return Chart(points, id: \.week) { point in
            LineMark(x: .value("Week", point.week.date), y: .value("Completion", point.value))
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            AreaMark(x: .value("Week", point.week.date), y: .value("Completion", point.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(values: [0, 50, 100]) { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
            }
        }
        .chartXAxis(.hidden)
        .frame(height: 110)
        .accessibilityLabel("\(focus?.name ?? "Overall completion") per finished week")
    }

    private func grid(_ data: HabitConsistency) -> some View {
        VStack(spacing: 6) {
            ForEach(data.rows) { row in
                let focused = focusID == row.id
                Button {
                    focusID = focused ? "all" : row.id
                } label: {
                    HStack(spacing: 8) {
                        Circle().fill(areas.color(row.areaId)).frame(width: 7, height: 7)
                        Text(row.name)
                            .font(.caption.weight(focused ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(width: 92, alignment: .leading)
                        HStack(spacing: 3) {
                            ForEach(Array(row.pct.enumerated()), id: \.offset) { index, value in
                                cell(value, running: index == row.pct.count - 1)
                            }
                        }
                    }
                    .opacity(focusID == "all" || focused ? 1 : 0.4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.name)
                .accessibilityValue(row.pct.last.flatMap { $0 }.map { "this week \(Int($0.rounded())) percent" } ?? "this week nothing yet")
                .accessibilityHint(focused ? "Shows all habits" : "Puts this habit in focus")
            }
        }
    }

    private func cell(_ value: Double?, running: Bool) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(value.map { Color.accentColor.opacity(0.12 + 0.88 * min(1, $0 / 100)) } ?? Color.clear)
            .overlay {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(running ? Color.accentColor : Color.secondary.opacity(value == nil ? 0.15 : 0), lineWidth: running ? 1.5 : 1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 16)
    }

    private func load() async {
        do {
            let series = try await store.series(weeks: range)
            data = HabitConsistency(series: series)
            if focusID != "all", data?.rows.contains(where: { $0.id == focusID }) != true { focusID = "all" }
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }
}
