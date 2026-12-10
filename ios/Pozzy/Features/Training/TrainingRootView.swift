import Charts
import SwiftUI

/// Project Locked In: the countdown and week of the block, goal and prediction, the shown week
/// day by day (tap a session to log, tick, skip or move it), the long run per week across the
/// block, and the recent runs with knee pain. Until Apple Health is connected (or the card is
/// closed) a card offers to import runs; pull to refresh imports too.
struct TrainingRootView: View {
    var body: some View {
        StoreHost(TrainingStore.init) { store in
            TrainingScreen(store: store)
        }
    }
}

struct TrainingScreen: View {
    let store: TrainingStore

    @Environment(TrainingHealthStore.self) private var health
    @State private var opened: TrainingSession?
    @State private var toast: ToastMessage?
    @State private var connecting = false

    private var tint: Color { AppModule.training.color }

    var body: some View {
        content
            .navigationTitle("Locked In")
            .navigationBarTitleDisplayMode(.large)
            .refreshable {
                await health.importRuns()
                await store.load()
            }
            .task { if !store.hasLoaded { await store.load() } }
            // A tick on Today or the Habits tab changes sessions here too.
            .onAppear { if store.hasLoaded { Task { await store.refresh() } } }
            // An import (the app coming to the front, say) or a rating changed runs.
            .onChange(of: health.changes) { Task { await store.refresh() } }
            .toast($toast)
            .trainingHealthToasts($toast)
            .sheet(item: $opened) { session in
                TrainingSessionSheet(store: store, initial: session) { message in
                    toast = message
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let overview = store.overview {
            if overview.plan == nil {
                ContentUnavailableView(
                    "No training plan",
                    systemImage: AppModule.training.symbol,
                    description: Text("A Locked In block starts from the plan made in the API. Once it exists, its weeks show here.")
                )
            } else {
                list(overview)
            }
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load Locked In", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private func list(_ overview: TrainingOverview) -> some View {
        List {
            Section {
                header(overview)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 8, trailing: 4))
            }
            .listSectionSpacing(.compact)

            if health.showsConnectCard {
                Section {
                    TrainingHealthConnectCard(busy: connecting, onConnect: connect) {
                        withAnimation { health.dismissCard() }
                    }
                }
            }

            Section {
                goalTiles(overview)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            if let prediction = overview.prediction {
                Section {
                    LabeledContent("Race pace", value: TrainingFormat.pace(prediction.racePaceS))
                    LabeledContent("Tempo", value: TrainingFormat.pace(prediction.tempoPaceS))
                    LabeledContent("Easy", value: TrainingFormat.paceRange(prediction.easyPaceS))
                    LabeledContent("10 km", value: TrainingFormat.duration(prediction.tenKS))
                } header: {
                    Text("Paces")
                } footer: {
                    Text("From the \(prediction.fromRun.sessionTitle ?? "test") on \(TrainingFormat.day(prediction.fromRun.date)): \(TrainingFormat.km(prediction.fromRun.distanceM)) in \(TrainingFormat.duration(prediction.fromRun.durationS)).")
                }
                .monospacedDigit()
            }

            weekSections

            if !overview.weeks.isEmpty {
                Section {
                    longRunChart(overview)
                } header: {
                    HStack { Text("Long run per week"); Spacer(); Text("km") }
                }
            }

            Section {
                if overview.runs.isEmpty {
                    Text("No runs logged yet. Tap a run session to log one.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(overview.runs) { run in
                        TrainingRunRow(run: run)
                    }
                }
            } header: {
                Text("Recent runs")
            } footer: {
                Text("Knee pain at most 3 during a run and no worse the next morning. From 4 the next longer run gets a hint.")
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Header

    private func header(_ overview: TrainingOverview) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow(overview).uppercased())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(TrainingFormat.countdown(overview))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.primary)
                if let plan = overview.plan {
                    Text("\(plan.raceName ?? "Race") · \(TrainingFormat.day(plan.raceDate))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func eyebrow(_ overview: TrainingOverview) -> String {
        guard let plan = overview.plan else { return "" }
        if let week = overview.week { return "Week \(week) of \(overview.weeksTotal)" }
        if overview.today < plan.startDate { return "\(overview.weeksTotal) weeks" }
        return "Block done"
    }

    // MARK: - Goal and prediction

    private func goalTiles(_ overview: TrainingOverview) -> some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                if let goal = overview.plan?.goalTimeS {
                    tile("Goal", TrainingFormat.duration(goal), TrainingFormat.pace(overview.plan?.goalPaceS), symbol: "flag.checkered", color: tint)
                } else {
                    tile("Goal", "Finish", "Finishing strong is the floor", symbol: "flag.checkered", color: tint)
                }
                if let prediction = overview.prediction {
                    tile("Predicted", TrainingFormat.duration(prediction.halfS),
                         prediction.vsGoalS.map(TrainingFormat.versusGoal) ?? TrainingFormat.pace(prediction.racePaceS),
                         symbol: "chart.line.uptrend.xyaxis",
                         color: (prediction.vsGoalS ?? 0) > 0 ? .orange : .green)
                } else {
                    nextTestTile(overview.nextTest)
                }
            }
        }
    }

    private func nextTestTile(_ test: TrainingNextTest?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Predicted").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Image(systemName: "stopwatch").foregroundStyle(.secondary)
                Text("Not yet")
            }
            .font(.system(.title3, design: .rounded).weight(.bold))
            Text(test.map { "The \($0.title) on \(TrainingFormat.day($0.date)) sets your paces." } ?? "Log a test run to get a prediction.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func tile(_ title: String, _ value: String, _ caption: String, symbol: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(value).monospacedDigit()
            }
            .font(.system(.title3, design: .rounded).weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Text(caption)
                .font(.caption)
                .foregroundStyle(title == "Predicted" ? color : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    // MARK: - The week

    @ViewBuilder
    private var weekSections: some View {
        Section {
            weekNavigator
            if let week = store.week {
                weekTotals(week)
            }
            if let error = store.weekError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }

        if let week = store.week {
            ForEach(week.days) { day in
                Section {
                    dayRows(day)
                } header: {
                    dayHeader(day)
                }
            }
        }
    }

    private var weekNavigator: some View {
        let monday = store.shownMonday
        let isCurrent = monday == store.overview?.today.monday
        return HStack(spacing: 8) {
            Button { step(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!store.canGoBack || store.loadingWeek)
            .accessibilityLabel("Previous week")

            Spacer(minLength: 0)
            let label = VStack(spacing: 2) {
                Text(store.week?.week.map { "Week \($0) of \(store.plan?.weeks ?? 13)" } ?? "Outside the block")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(monday.map { TrainingFormat.weekRange($0) + (isCurrent ? "" : " · back to this week") } ?? "")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            if isCurrent {
                label.accessibilityElement(children: .combine)
            } else {
                Button {
                    Task { await store.showCurrentWeek() }
                } label: {
                    label
                }
                .buttonStyle(.plain)
                .accessibilityHint("Goes back to this week")
            }
            Spacer(minLength: 0)

            Button { step(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!store.canGoForward || store.loadingWeek)
            .accessibilityLabel("Next week")
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private func weekTotals(_ week: TrainingWeek) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(TrainingFormat.number(week.kmDone))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                    Text("of \(TrainingFormat.number(week.kmPlanned)) km")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                ProgressView(value: week.kmPlanned > 0 ? min(1, week.kmDone / week.kmPlanned) : 0)
                    .tint(week.kmPlanned > 0 && week.kmDone >= week.kmPlanned ? .green : tint)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(TrainingFormat.number(week.kmDone)) of \(TrainingFormat.number(week.kmPlanned)) kilometres run")
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Sessions").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("\(week.sessionsDone) of \(week.sessionsTotal) done")
                        .font(.subheadline)
                        .monospacedDigit()
                }
                ProgressRing(done: week.sessionsDone, total: week.sessionsTotal, size: 44, lineWidth: 5, showsLabel: false)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.vertical, 4)
    }

    private func dayHeader(_ day: TrainingDay) -> some View {
        HStack(spacing: 6) {
            Text(TrainingFormat.day(day.date))
                .foregroundStyle(day.today ? Color.accentColor : Color.secondary)
            if day.today { TrainingChip(text: "Today", color: .accentColor) }
            if day.workDay { TrainingChip(text: "Work", color: .secondary, symbol: "briefcase.fill") }
            if day.restDay { TrainingChip(text: "Rest", color: .teal, symbol: "bed.double.fill") }
            Spacer(minLength: 0)
        }
        .textCase(nil)
        .font(.subheadline.weight(.semibold))
    }

    @ViewBuilder
    private func dayRows(_ day: TrainingDay) -> some View {
        if !day.events.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(day.events.enumerated()), id: \.offset) { _, event in
                    TrainingEventLine(event: event)
                }
            }
            .padding(.vertical, 1)
        }
        ForEach(day.sessions) { session in
            Button {
                opened = session
            } label: {
                TrainingSessionRow(session: session)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the session")
            .accessibilityIdentifier("training-session-\(day.weekday)-\(session.title)")
        }
        ForEach(day.extraRuns) { run in
            TrainingRunRow(run: run)
        }
        if day.sessions.isEmpty && day.extraRuns.isEmpty {
            Text(day.restDay ? "Rest. Nothing planned." : "Nothing planned.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func step(_ weeks: Int) {
        Task { await store.step(by: weeks) }
    }

    /// Asks Health for access and imports. New runs come back as the import's toast; with
    /// nothing new this says it is connected.
    private func connect() {
        connecting = true
        Task {
            let response = await health.connect()
            connecting = false
            if let response, response.newRuns.isEmpty {
                toast = ToastMessage(text: "Apple Health connected. \(TrainingFormat.importSummary(response))")
            } else if response == nil, health.lastFailed, let summary = health.lastSummary {
                toast = ToastMessage(text: summary, isError: true)
            }
        }
    }

    // MARK: - Long run chart

    private func longRunChart(_ overview: TrainingOverview) -> some View {
        let current = store.week?.week ?? overview.week
        let points = overview.weeks.map { week in
            (week: week.week, planned: Double(week.long?.plannedM ?? 0) / 1000, done: Double(week.long?.doneM ?? 0) / 1000)
        }
        return VStack(alignment: .leading, spacing: 10) {
            Chart {
                ForEach(points, id: \.week) { point in
                    let label = String(point.week)
                    BarMark(x: .value("Week", label), yStart: .value("Start", 0), yEnd: .value("Planned", point.planned))
                        .foregroundStyle(tint.opacity(point.week == current ? 0.45 : 0.22))
                        .cornerRadius(3)
                    if point.done > 0 {
                        BarMark(x: .value("Week", label), yStart: .value("Start", 0), yEnd: .value("Done", point.done), width: .ratio(0.5))
                            .foregroundStyle(tint)
                            .cornerRadius(2)
                    }
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    let label = value.as(String.self) ?? ""
                    AxisValueLabel {
                        Text(label)
                            .font(.caption2.weight(Int(label) == current ? .bold : .regular))
                            .foregroundStyle(Int(label) == current ? Color.primary : Color.secondary)
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 170)
            .accessibilityLabel("Long run per week, planned and done")

            HStack(spacing: 12) {
                legend(tint.opacity(0.22), "planned")
                legend(tint, "done")
                if let current { legend(tint.opacity(0.45), "week \(current)") }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }
}
