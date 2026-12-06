import SwiftUI

// One section per web widget. Each renders from its own slot in the store: its value, or its
// error with a retry, so one failing endpoint only affects its own section.

// MARK: - Three do's

struct OverviewDosSection: View {
    let store: OverviewStore
    let run: OverviewRunner
    @State private var draft = ""
    @FocusState private var adding: Bool

    var body: some View {
        Section {
            let dos = store.dos.value ?? []
            OverviewTitleRow(title: "Three do's", detail: dos.isEmpty ? "" : "\(dos.filter(\.done).count) of \(dos.count) done") {
                GoalsRootView()
            }
            if let error = store.dos.error, store.dos.value == nil {
                OverviewErrorRow(message: error, retry: store.loadDos)
            } else {
                ForEach(dos) { item in
                    row(item)
                }
                if dos.count < 3 {
                    addRow
                }
            }
        } header: {
            // Uppercased here: the list's own uppercasing clipped a label that changes.
            Text(OverviewFormat.dateline(store.today).uppercased())
                .textCase(nil)
        } footer: {
            if store.dos.value?.isEmpty == true {
                Text("Three things that would make today a good day.")
            }
        }
    }

    private func row(_ item: OverviewDo) -> some View {
        HStack(spacing: 10) {
            OverviewCheck(done: item.done, label: item.done ? "Mark \(item.title) not done" : "Mark \(item.title) done") {
                toggle(item)
            }
            Text(item.title)
                .foregroundStyle(item.done ? .secondary : .primary)
                .strikethrough(item.done, color: .secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if item.warning {
                Text("Rolled \(item.rollCount)x")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            } else if item.rollCount > 0 {
                Text("Rolled")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { toggle(item) } label: {
                Label(item.done ? "Undo" : "Done", systemImage: item.done ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(item.done ? .gray : .green)
        }
    }

    private var addRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            TextField("Add a do", text: $draft)
                .focused($adding)
                .submitLabel(.done)
                .onSubmit(add)
            if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
                Button("Add", action: add)
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
            }
        }
    }

    private func toggle(_ item: OverviewDo) {
        run {
            try await store.toggle(item)
            return nil
        }
    }

    private func add() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        draft = ""
        run {
            try await store.addDo(title)
            return nil
        }
    }
}

// MARK: - Today's events

/// An event or a scheduled task on today's list.
nonisolated struct OverviewAgendaItem: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case event, linked, task }

    let id: String
    let title: String
    let start: Date?
    let end: Date?
    let allDay: Bool
    let location: String?
    let kind: Kind
}

nonisolated extension OverviewAgenda {
    /// Events plus the scheduled tasks not on iCloud yet, all-day first, then by start, as the
    /// web widget lists them.
    var overviewItems: [OverviewAgendaItem] {
        let linked = Set(events.compactMap(\.taskId))
        let fromEvents = events.map {
            OverviewAgendaItem(id: "e-\($0.id)", title: $0.title, start: $0.start, end: $0.end, allDay: $0.allDay, location: $0.location, kind: $0.taskId == nil ? .event : .linked)
        }
        let fromTasks = tasks.filter { !linked.contains($0.id) }.map {
            OverviewAgendaItem(id: "t-\($0.id)", title: $0.title, start: $0.scheduledStart, end: $0.scheduledEnd, allDay: false, location: nil, kind: .task)
        }
        return (fromEvents + fromTasks).sorted { a, b in
            if a.allDay != b.allDay { return a.allDay }
            return (a.start ?? .distantFuture) < (b.start ?? .distantFuture)
        }
    }
}

struct OverviewAgendaSection: View {
    let store: OverviewStore

    var body: some View {
        Section {
            let items = store.agenda.value?.overviewItems ?? []
            OverviewTitleRow(title: "Today", detail: items.isEmpty ? "Agenda" : OverviewFormat.count(items.count, "item")) {
                AgendaRootView()
            }
            if let error = store.agenda.error, store.agenda.value == nil {
                OverviewErrorRow(message: error, retry: store.loadAgenda)
            } else if items.isEmpty {
                OverviewEmptyRow(text: "No events today")
            } else {
                ForEach(items) { item in
                    row(item)
                }
            }
        }
    }

    private func row(_ item: OverviewAgendaItem) -> some View {
        let past = item.end.map { $0 < .now } ?? false
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if item.allDay {
                    Text("All day")
                } else {
                    Text(item.start.map(APIDate.time) ?? "")
                    Text(item.end.map(APIDate.time) ?? "")
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(width: 52, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .foregroundStyle(past ? .secondary : .primary)
                    .lineLimit(2)
                if let location = item.location, !location.isEmpty {
                    Text(location)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            switch item.kind {
            case .task:
                Text("Task").font(.subheadline).foregroundStyle(.green)
            case .linked:
                Text("Linked").font(.subheadline).foregroundStyle(.blue)
            case .event:
                EmptyView()
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Briefing

struct OverviewBriefingSection: View {
    let store: OverviewStore
    let run: OverviewRunner
    let openReply: () -> Void

    private var briefing: OverviewBriefing? { store.briefing.value?.briefing }

    var body: some View {
        Section {
            OverviewTitleLabel(title: "Briefing", detail: meta)
            if let error = store.briefing.error, store.briefing.value == nil {
                OverviewErrorRow(message: error, retry: store.loadBriefing)
            } else {
                if store.isGeneratingBriefing {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Writing the briefing")
                            .foregroundStyle(.secondary)
                    }
                } else if let briefing {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(paragraphs(briefing).enumerated()), id: \.offset) { _, paragraph in
                            Text(paragraph)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                    .textSelection(.enabled)
                } else {
                    Text("No briefing for today yet. It is generated at the time set in Settings, or on demand.")
                        .foregroundStyle(.secondary)
                }
                actions
            }
        }
    }

    private var meta: String {
        guard let briefing else { return "" }
        let source = briefing.source == "claude" ? "Claude" : "Rules"
        guard let at = briefing.generatedAt else { return source }
        return "\(source), \(APIDate.time(at))"
    }

    private var pendingCount: Int {
        briefing?.notes.last?.actions.filter { !$0.applied }.count ?? 0
    }

    private var actions: some View {
        HStack {
            Button {
                run {
                    try await store.generateBriefing()
                    return nil
                }
            } label: {
                Label(briefing == nil ? "Generate" : "Regenerate", systemImage: "arrow.clockwise")
            }
            .disabled(store.isGeneratingBriefing)
            Spacer()
            if briefing != nil {
                Button(action: openReply) {
                    Label(pendingCount > 0 ? "Reply (\(pendingCount))" : "Reply", systemImage: "bubble.left")
                }
            }
        }
        .buttonStyle(.borderless)
        .font(.subheadline.weight(.semibold))
    }

    private func paragraphs(_ briefing: OverviewBriefing) -> [String] {
        briefing.text
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Tasks due

struct OverviewTasksSection: View {
    let store: OverviewStore
    let run: OverviewRunner
    @Environment(AreasStore.self) private var areas

    var body: some View {
        Section {
            let tasks = store.tasks.value ?? []
            OverviewTitleRow(title: "Due today or overdue", detail: tasks.isEmpty ? "" : "\(tasks.count)") {
                TasksRootView()
            }
            if let error = store.tasks.error, store.tasks.value == nil {
                OverviewErrorRow(message: error, retry: store.loadTasks)
            } else if tasks.isEmpty {
                OverviewEmptyRow(text: "Nothing due")
            } else {
                ForEach(tasks) { task in
                    row(task)
                }
            }
        }
    }

    private func row(_ task: OverviewTask) -> some View {
        HStack(spacing: 10) {
            OverviewCheck(done: false, label: "Complete \(task.title)") { complete(task) }
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let due = task.dueDate {
                        let overdue = due < store.today
                        Text(overdue ? "Overdue, \(OverviewFormat.shortDay(due))" : "Today")
                            .foregroundStyle(overdue ? .red : .orange)
                    }
                    if let area = areas.area(task.areaId) {
                        AreaLabel(name: area.name, color: areas.color(area.id))
                    }
                }
                .font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { complete(task) } label: {
                Label("Complete", systemImage: "checkmark")
            }
            .tint(.green)
        }
    }

    private func complete(_ task: OverviewTask) {
        run {
            try await store.complete(task)
            return ToastMessage(text: "Completed: \(task.title)")
        }
    }
}

// MARK: - Habits today

struct OverviewHabitsSection: View {
    let store: OverviewStore
    let run: OverviewRunner

    var body: some View {
        let habits = store.habitsToday
        let today = store.habits.value?.today ?? store.today
        if let error = store.habits.error, store.habits.value == nil {
            Section {
                OverviewTitleRow(title: "Habits today") { HabitsRootView() }
                OverviewErrorRow(message: error, retry: store.loadHabits)
            }
        } else if !habits.isEmpty {
            Section {
                let done = habits.filter { $0.overviewDone(today: today) }.count
                OverviewTitleRow(title: "Habits today", detail: "\(done) of \(habits.count) done") {
                    HabitsRootView()
                }
                ForEach(habits) { habit in
                    row(habit, today: today)
                }
            }
        }
    }

    private func row(_ habit: OverviewHabit, today: Day) -> some View {
        let tint = Color(hex: habit.areaColor) ?? .accentColor
        let done = habit.overviewDone(today: today)
        return HStack(spacing: 12) {
            OverviewDot(color: tint, size: 10)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .lineLimit(1)
                meta(habit, today: today)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if habit.overviewIsCount {
                Button { tick(habit) } label: {
                    Text("+1")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(tint)
                .accessibilityLabel("Add one to \(habit.name)")
            } else {
                OverviewCheck(done: done, tint: tint, label: done ? "Mark \(habit.name) not done" : "Mark \(habit.name) done") {
                    tick(habit)
                }
            }
        }
    }

    @ViewBuilder
    private func meta(_ habit: OverviewHabit, today: Day) -> some View {
        if habit.overviewIsCount {
            let target = habit.targetValue.map { " of \(OverviewFormat.number($0))" } ?? ""
            Text("\(OverviewFormat.number(habit.weekTotal))\(target) this week")
                .font(.footnote)
                .foregroundStyle(habit.weekMet == true ? .green : .secondary)
                .monospacedDigit()
        } else if habit.overviewCell(on: today)?.status == "skipped" {
            Text("Skipped today")
                .font(.footnote)
                .foregroundStyle(.orange)
        } else if habit.streak > 1 {
            HStack(spacing: 2) {
                Image(systemName: "flame.fill")
                Text("\(habit.streak)").monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(.orange)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(habit.streak) day streak")
        }
    }

    private func tick(_ habit: OverviewHabit) {
        run {
            let message = try await store.tick(habit)
            return ToastMessage(text: message, undo: {
                Task { try? await store.untick(habit) }
            })
        }
    }
}

// MARK: - Hours this week

struct OverviewHoursSection: View {
    let store: OverviewStore

    var body: some View {
        Section {
            OverviewTitleRow(title: "Hours this week", detail: store.hours.value.map { OverviewFormat.hours($0.totalMinutes) } ?? "") {
                HoursRootView()
            }
            if let error = store.hours.error, store.hours.value == nil {
                OverviewErrorRow(message: error, retry: store.loadHours)
            } else if let hours = store.hours.value {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(OverviewFormat.hours(hours.totalMinutes))
                        .font(.title.weight(.bold))
                        .monospacedDigit()
                    Text("this week")
                        .foregroundStyle(.secondary)
                }
                ForEach(hours.areas.filter { $0.areaId != nil || $0.minutes > 0 }, id: \.area) { row in
                    bar(row)
                }
                if let pending = store.hourSuggestions, !pending.items.isEmpty {
                    NavigationLink {
                        HoursRootView()
                    } label: {
                        Label {
                            Text("\(OverviewFormat.count(pending.items.count, "entry", "entries")) to confirm from your agenda, \(OverviewFormat.hours(pending.totalMinutes))")
                        } icon: {
                            Image(systemName: "calendar.badge.clock")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                    }
                }
            }
        }
    }

    private func bar(_ row: OverviewHours.Row) -> some View {
        let color = Color(hex: row.color) ?? .secondary
        let fraction: Double = {
            if let target = row.targetMinutes, target > 0 { return min(1, Double(row.minutes) / Double(target)) }
            return row.minutes > 0 ? 1 : 0
        }()
        return HStack(spacing: 12) {
            HStack(spacing: 8) {
                OverviewDot(color: color)
                Text(row.area)
                    .lineLimit(1)
            }
            .frame(width: 104, alignment: .leading)
            ProgressView(value: fraction)
                .tint(color)
            Group {
                if let target = row.targetMinutes {
                    Text("\(OverviewFormat.hours(row.minutes))\(Text(" / \(OverviewFormat.hours(target))").foregroundStyle(.secondary))")
                } else {
                    Text(OverviewFormat.hours(row.minutes))
                }
            }
            .font(.subheadline)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            // A shared minimum keeps the bars the same length unless a value is very long.
            .frame(minWidth: 96, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Top emails

struct OverviewMailSection: View {
    let store: OverviewStore
    let run: OverviewRunner

    var body: some View {
        Section {
            OverviewTitleRow(title: "Top emails", detail: "Inbox") { MailRootView() }
            if let error = store.mail.error, store.mail.value == nil {
                OverviewErrorRow(message: error, retry: store.loadMail)
            } else if let emails = store.mail.value {
                if emails.isEmpty {
                    OverviewEmptyRow(text: "Inbox handled")
                } else {
                    ForEach(emails) { email in
                        row(email)
                    }
                }
            }
        }
    }

    private func row(_ email: OverviewEmail) -> some View {
        HStack(alignment: .top, spacing: 10) {
            OverviewCheck(done: false, label: "Mark handled: \(email.subject)") { handled(email) }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    OverviewDot(color: Color(hex: email.account?.color) ?? .secondary)
                    Text(sender(email))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("P\(email.priority)")
                        .foregroundStyle(OverviewPriority.color(email.priority))
                        .fontWeight(.semibold)
                        .accessibilityLabel(OverviewPriority.name(email.priority))
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                Text(email.subject.isEmpty ? "(no subject)" : email.subject)
                    .lineLimit(2)
                if email.needsReply {
                    Text("Needs a reply")
                        .font(.footnote)
                        .foregroundStyle(.blue)
                }
            }
            .padding(.top, 6)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { handled(email) } label: {
                Label("Handled", systemImage: "checkmark")
            }
            .tint(.green)
        }
        .contextMenu {
            Button { handled(email) } label: {
                Label("Mark handled", systemImage: "checkmark.circle")
            }
            if let raw = email.gmailUrl, let url = URL(string: raw) {
                Link(destination: url) {
                    Label("Open in Gmail", systemImage: "arrow.up.right.square")
                }
            }
        }
    }

    private func sender(_ email: OverviewEmail) -> String {
        if let name = email.fromName, !name.isEmpty { return name }
        return email.fromEmail ?? ""
    }

    private func handled(_ email: OverviewEmail) {
        run {
            try await store.markHandled(email)
            return ToastMessage(text: "Marked handled", undo: {
                Task { try? await store.markUnhandled(email) }
            })
        }
    }
}

/// Mail priority 1 to 4, coloured as the web app's badges.
nonisolated enum OverviewPriority {
    static func color(_ priority: Int) -> Color {
        switch priority {
        case 1: .red
        case 2: .orange
        case 3: .blue
        default: .secondary
        }
    }

    static func name(_ priority: Int) -> String {
        switch priority {
        case 1: "Urgent"
        case 2: "Important"
        case 3: "Normal"
        default: "Low"
        }
    }
}

// MARK: - Weekly goals

struct OverviewGoalsSection: View {
    let store: OverviewStore
    let run: OverviewRunner
    @Environment(AreasStore.self) private var areas

    var body: some View {
        Section {
            let goals = store.goals.value?.goals ?? []
            OverviewTitleRow(title: "Weekly goals", detail: goals.isEmpty ? "" : "\(goals.filter(\.done).count) of \(goals.count) done") {
                GoalsRootView()
            }
            if let error = store.goals.error, store.goals.value == nil {
                OverviewErrorRow(message: error, retry: store.loadGoals)
            } else if goals.isEmpty {
                OverviewEmptyRow(text: "No goals this week")
            } else {
                ForEach(goals) { goal in
                    row(goal)
                }
            }
        } footer: {
            if store.goals.value?.goals.isEmpty == true {
                Text("Set a few in Goals, or let the weekly review draft them.")
            }
        }
    }

    private func row(_ goal: OverviewGoal) -> some View {
        let tint = goal.areaId.map { areas.color($0) } ?? .accentColor
        return HStack(spacing: 10) {
            OverviewCheck(done: goal.done, tint: .green, label: goal.done ? "Mark \(goal.title) not done" : "Mark \(goal.title) done") {
                run {
                    try await store.toggle(goal)
                    return nil
                }
            }
            HStack(spacing: 6) {
                Text(goal.title)
                    .foregroundStyle(goal.done ? .secondary : .primary)
                    .strikethrough(goal.done, color: .secondary)
                    .lineLimit(2)
                if goal.areaId != nil {
                    OverviewDot(color: tint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let target = goal.targetValue {
                Text("\(OverviewFormat.number(goal.currentValue ?? 0))/\(OverviewFormat.number(target))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Button {
                    run {
                        try await store.addOne(goal)
                        return nil
                    }
                } label: {
                    Text("+1")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 28)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityLabel("Add one to \(goal.title)")
            }
        }
    }
}

// MARK: - Deadlines

struct OverviewDeadlinesSection: View {
    let store: OverviewStore

    var body: some View {
        if let error = store.upcoming.error, store.upcoming.value == nil {
            Section {
                OverviewTitleRow(title: "Next two weeks") { StudyRootView() }
                OverviewErrorRow(message: error, retry: store.loadUpcoming)
            }
        } else if let upcoming = store.upcoming.value, !(upcoming.deadlines.isEmpty && upcoming.applicationSteps.isEmpty) {
            Section {
                OverviewTitleRow(title: "Next two weeks", detail: "Study") { StudyRootView() }
                ForEach(upcoming.deadlines) { deadline in
                    row(
                        title: deadline.title,
                        meta: deadline.courseCode ?? deadline.courseName ?? "",
                        when: OverviewFormat.dayTime(deadline.dueAt, today: upcoming.today),
                        day: Day(deadline.dueAt),
                        today: upcoming.today
                    )
                }
                ForEach(upcoming.applicationSteps) { step in
                    row(
                        title: "\(step.company): \(step.nextStep ?? "next step")",
                        meta: step.status.capitalized,
                        when: step.nextStepDate.map { OverviewFormat.relativeDay($0, today: upcoming.today) } ?? "",
                        day: step.nextStepDate,
                        today: upcoming.today
                    )
                }
            }
        }
    }

    private func row(title: String, meta: String, when: String, day: Day?, today: Day) -> some View {
        let days = day.map { today.days(until: $0) } ?? 99
        let color: Color = days < 0 ? .red : (days <= 3 ? .orange : .secondary)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .lineLimit(2)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(when)
                .font(.subheadline)
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - AI spend

struct OverviewSpendSection: View {
    let store: OverviewStore

    var body: some View {
        Section {
            OverviewTitleRow(title: "AI spend", detail: "Details") { SettingsSpendView() }
            if let error = store.spend.error, store.spend.value == nil {
                OverviewErrorRow(message: error, retry: store.loadSpend)
            } else if let spend = store.spend.value {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(OverviewFormat.usd(spend.month.cost))
                            .font(.title.weight(.bold))
                            .monospacedDigit()
                        Text(summary(spend))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    if let budget = spend.budgetUsd, budget > 0 {
                        let fraction = min(1, spend.month.cost / budget)
                        ProgressView(value: fraction)
                            .tint(fraction >= 0.8 ? .orange : .accentColor)
                            .accessibilityLabel("\(Int(fraction * 100)) percent of the monthly budget")
                    }
                    OverviewSpendBars(days: spend.last7Days)
                }
                .padding(.vertical, 4)
                if spend.month.byFeature.isEmpty {
                    OverviewEmptyRow(text: "No AI calls this month")
                } else {
                    ForEach(spend.month.byFeature.prefix(3), id: \.feature) { feature in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(OverviewFormat.featureName(feature.feature))
                                Text(OverviewFormat.count(feature.calls, "call") + (feature.failed > 0 ? ", \(feature.failed) failed" : ""))
                                    .font(.footnote)
                                    .foregroundStyle(feature.failed > 0 ? .red : .secondary)
                            }
                            Spacer()
                            Text(OverviewFormat.usd(feature.cost))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private func summary(_ spend: OverviewSpend) -> String {
        let budget = spend.budgetUsd.map { " of \(OverviewFormat.usd($0))" } ?? ""
        return "this month\(budget), \(OverviewFormat.usd(spend.todayCost)) today"
    }
}

/// Seven small columns, one per day, scaled to the most expensive day.
struct OverviewSpendBars: View {
    let days: [OverviewSpend.DayCost]

    var body: some View {
        let top = max(0.0001, days.map(\.cost).max() ?? 0)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(days, id: \.date) { day in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Color.secondary.opacity(day.cost > 0 ? 0.55 : 0.2))
                        .frame(height: max(2, 30 * day.cost / top))
                        .frame(maxHeight: 30, alignment: .bottom)
                    Text("\(day.date.day)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spend over the last 7 days")
    }
}
