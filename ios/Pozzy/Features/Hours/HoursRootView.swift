import SwiftUI

/// Hours: the timer on top (kept on the device, it survives the app being closed), the agenda
/// events waiting to be logged, the week per area against the targets from Settings, and the
/// week's entries by day. Tap an entry to edit it, swipe it to delete.
struct HoursRootView: View {
    var body: some View {
        StoreHost(HoursStore.init) { store in
            HoursScreen(store: store)
        }
        .navigationTitle("Hours")
    }
}

private enum HoursSheetTarget: Identifiable {
    case create(Day)
    case edit(HoursLog)
    case suggestion(HoursSuggestion)
    /// A timer that ran past 12 hours: checked in the sheet before it is logged.
    case longTimer(HoursDraft, ran: Int)

    var id: String {
        switch self {
        case .create(let day): "new-\(day.iso)"
        case .edit(let log): "edit-\(log.id)"
        case .suggestion(let item): "suggestion-\(item.ref)"
        case .longTimer: "timer"
        }
    }
}

struct HoursScreen: View {
    @Bindable var store: HoursStore

    @Environment(AreasStore.self) private var areas
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: HoursSheetTarget?
    @State private var pendingDelete: HoursLog?
    @State private var confirmDiscard = false
    @State private var stopping = false
    @State private var busyRefs: Set<String> = []
    @State private var showAllSuggestions = false
    @State private var toast: ToastMessage?
    @State private var savedTrigger = 0
    @State private var tapTrigger = 0

    var body: some View {
        content
            .navigationTitle("Hours")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheet = .create(store.isCurrentWeek ? store.today : store.weekStart) } label: {
                        Label("Log time", systemImage: "plus")
                    }
                }
            }
            .toast($toast)
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await store.refreshOnForeground() } }
            }
            .sensoryFeedback(.success, trigger: savedTrigger)
            .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
            .sheet(item: $sheet) { target in sheetView(target) }
            .confirmationDialog("Discard the running timer?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Timer", role: .destructive) {
                    tapTrigger += 1
                    store.discardTimer()
                }
            } message: {
                Text("The time is not logged.")
            }
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load hours", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private var list: some View {
        List {
            timerSection
            if let suggestions = store.suggestions, !suggestions.items.isEmpty {
                suggestionSection(suggestions)
            }
            weekSection
            entrySections
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    // MARK: - Timer

    private var timerSection: some View {
        Section {
            HoursTimerCard(
                startedAt: store.timer.startedAt,
                stopping: stopping,
                onStart: {
                    tapTrigger += 1
                    store.startTimer()
                },
                onStop: stop,
                onDiscard: { confirmDiscard = true }
            )
            Picker("Area", selection: $store.timer.areaId) {
                Text("None").tag(String?.none)
                ForEach(areas.areas) { area in
                    Text(area.name).tag(Optional(area.id))
                }
            }
            TextField("What are you working on?", text: $store.timer.note)
            TextField("Tags, comma separated", text: $store.timer.tags)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } footer: {
            Text("Stop logs the time. The timer keeps running when you leave the app.")
        }
    }

    private func stop() {
        guard let startedAt = store.timer.startedAt else { return }
        let ran = store.timer.minutes()
        if ran > 12 * 60 {
            // Probably left running: let the time be checked before it is logged.
            let body = store.timerBody()
            let draft = HoursDraft(date: Day(startedAt), minutes: body.minutes, areaId: body.areaId, note: store.timer.note, tags: store.timer.tags)
            sheet = .longTimer(draft, ran: ran)
            return
        }
        tapTrigger += 1
        stopping = true
        Task {
            do {
                let log = try await store.finishTimer(with: store.timerBody())
                toast = ToastMessage(text: logged(log))
                savedTrigger += 1
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
            stopping = false
        }
    }

    private func logged(_ log: HoursLog) -> String {
        let note = (log.note ?? "").isEmpty ? "" : " for \u{201C}\(log.note ?? "")\u{201D}"
        return "Logged \(HoursFormat.minutes(log.minutes))\(note)"
    }

    // MARK: - Suggestions

    private func suggestionSection(_ suggestions: HoursSuggestions) -> some View {
        // A long list would push the week and the entries off the screen: three, then the rest on request.
        let shown = showAllSuggestions ? suggestions.items : Array(suggestions.items.prefix(3))
        let hidden = suggestions.items.count - shown.count
        return Section {
            ForEach(shown) { item in
                HoursSuggestionRow(
                    item: item,
                    busy: busyRefs.contains(item.ref),
                    onOpen: { sheet = .suggestion(item) },
                    onLog: { accept([item]) }
                )
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button { accept([item]) } label: {
                        Label("Log", systemImage: "checkmark")
                    }
                    .tint(.green)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button { skip([item]) } label: {
                        Label("Skip", systemImage: "forward.end")
                    }
                    .tint(.gray)
                }
                .contextMenu {
                    Button { accept([item]) } label: { Label("Log", systemImage: "checkmark") }
                    Button { sheet = .suggestion(item) } label: { Label("Change and Log", systemImage: "pencil") }
                    Button { skip([item]) } label: { Label("Skip", systemImage: "forward.end") }
                }
            }
            if hidden > 0 || showAllSuggestions && suggestions.items.count > 3 {
                Button(hidden > 0 ? "Show \(hidden) More" : "Show Fewer") {
                    withAnimation { showAllSuggestions.toggle() }
                }
            }
            if suggestions.items.count > 1 {
                Button("Log All \(suggestions.items.count)") { accept(suggestions.items) }
                    .disabled(!busyRefs.isEmpty)
            }
        } header: {
            Text("From your agenda")
        } footer: {
            Text(suggestionFooter(suggestions))
        }
    }

    private func suggestionFooter(_ suggestions: HoursSuggestions) -> String {
        let parts = suggestions.perArea.map { "\($0.area) \(HoursFormat.minutes($0.minutes))" }.joined(separator: ", ")
        return "\(HoursFormat.minutes(suggestions.totalMinutes)) to confirm: \(parts). Swipe right to log, left to skip; tap to change the time or area first. Nothing is logged until you confirm."
    }

    private func accept(_ items: [HoursSuggestion]) {
        tapTrigger += 1
        let refs = items.map(\.ref)
        busyRefs.formUnion(refs)
        Task {
            do {
                let created = try await store.accept(items.map(\.acceptItem))
                if created.count == 1, let log = created.first {
                    toast = ToastMessage(text: logged(log))
                } else {
                    toast = ToastMessage(text: "Logged \(created.count) entries")
                }
                savedTrigger += 1
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
            busyRefs.subtract(refs)
        }
    }

    private func skip(_ items: [HoursSuggestion]) {
        tapTrigger += 1
        Task {
            do {
                try await store.skip(items.map(\.ref))
                toast = ToastMessage(text: items.count == 1 ? "Skipped \u{201C}\(items[0].title)\u{201D}" : "Skipped \(items.count) items")
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Week per area

    private var weekSection: some View {
        Section {
            HStack {
                Button { Task { await store.setWeek(store.weekStart.adding(days: -7)) } } label: {
                    Image(systemName: "chevron.left").frame(width: 32, height: 32)
                }
                .accessibilityLabel("Previous week")
                Spacer()
                VStack(spacing: 2) {
                    Text(HoursFormat.week(store.weekStart, today: store.today))
                        .font(.headline)
                    Text("\(HoursFormat.minutes(store.summary?.totalMinutes ?? 0)) logged")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button { Task { await store.setWeek(store.weekStart.adding(days: 7)) } } label: {
                    Image(systemName: "chevron.right").frame(width: 32, height: 32)
                }
                .disabled(store.isCurrentWeek)
                .accessibilityLabel("Next week")
            }
            .buttonStyle(.borderless)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 } // the centred title would start the separator mid-row

            let rows = store.areaTotals
            let busiest = max(1, rows.map(\.minutes).max() ?? 1)
            ForEach(rows, id: \.area) { row in
                HoursAreaRow(row: row, busiest: busiest)
            }
        } header: {
            Text("By life area")
        }
    }

    // MARK: - Entries

    @ViewBuilder
    private var entrySections: some View {
        let groups = store.logsByDay
        if groups.isEmpty {
            Section("Entries") {
                ContentUnavailableView(
                    "Nothing logged",
                    systemImage: "timer",
                    description: Text(store.isCurrentWeek ? "Start the timer or tap + to log time." : "Nothing was logged that week.")
                )
            }
        } else {
            ForEach(groups, id: \.day) { group in
                Section {
                    ForEach(group.logs) { log in
                        HoursLogRow(log: log, area: areas.area(log.areaId), color: areas.color(log.areaId)) {
                            sheet = .edit(log)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button { pendingDelete = log } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                        .contextMenu {
                            Button { sheet = .edit(log) } label: { Label("Edit", systemImage: "pencil") }
                            Button(role: .destructive) { pendingDelete = log } label: { Label("Delete", systemImage: "trash") }
                        }
                        // On the row, so the iOS 26 popover points at the entry being deleted.
                        .confirmationDialog(
                            "Delete this entry?",
                            isPresented: Binding(get: { pendingDelete?.id == log.id }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible
                        ) {
                            Button("Delete Entry", role: .destructive) { delete(log) }
                        } message: {
                            Text(HoursFormat.minutes(log.minutes) + ((log.note ?? "").isEmpty ? "" : ", " + (log.note ?? "")))
                        }
                    }
                } header: {
                    HStack {
                        Text(HoursFormat.relativeDay(group.day, today: store.today))
                        Spacer()
                        Text(HoursFormat.minutes(group.logs.reduce(0) { $0 + $1.minutes }))
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private func delete(_ log: HoursLog) {
        tapTrigger += 1
        Task {
            do {
                try await store.delete(log)
                toast = ToastMessage(text: "Deleted \(HoursFormat.minutes(log.minutes))" + ((log.note ?? "").isEmpty ? "" : " for \u{201C}\(log.note ?? "")\u{201D}"))
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheetView(_ target: HoursSheetTarget) -> some View {
        switch target {
        case .create(let day):
            HoursLogSheet(
                title: "Log Time",
                saveLabel: "Add",
                draft: HoursDraft(date: day, minutes: 30, areaId: nil, note: "", tags: ""),
                onSave: { draft in
                    await write {
                        let log = try await store.create(draft.logBody)
                        return logged(log)
                    }
                }
            )
        case .edit(let log):
            HoursLogSheet(
                title: "Edit Entry",
                saveLabel: "Save",
                draft: HoursDraft(date: log.date, minutes: log.minutes, areaId: log.areaId, note: log.note ?? "", tags: log.tags.joined(separator: ", ")),
                info: log.sourceRef.map { $0.hasPrefix("task:") ? "Logged from a completed task." : "Logged from an agenda event." },
                onSave: { draft in
                    await write {
                        let saved = try await store.update(log, with: draft.logBody)
                        return "Saved \(HoursFormat.minutes(saved.minutes))"
                    }
                },
                onDelete: {
                    await write {
                        try await store.delete(log)
                        return "Deleted \(HoursFormat.minutes(log.minutes))"
                    }
                }
            )
        case .suggestion(let item):
            HoursLogSheet(
                title: "Log Event",
                saveLabel: "Log",
                draft: HoursDraft(date: item.date, minutes: item.minutes, areaId: item.areaId, note: item.title, tags: ""),
                info: "\(item.kind == "task" ? "Completed task" : "Agenda event"), \(HoursFormat.shortDay(item.date)), \(HoursFormat.suggestionTime(item)).",
                onSave: { draft in
                    await write {
                        let body = draft.logBody
                        let pick = HoursAcceptItem(ref: item.ref, date: draft.date, minutes: draft.minutes, areaId: draft.areaId, tags: body.tags, note: body.note)
                        let created = try await store.accept([pick])
                        return created.first.map(logged) ?? "Already logged"
                    }
                }
            )
        case .longTimer(let draft, let ran):
            HoursLogSheet(
                title: "Stop Timer",
                saveLabel: "Log",
                draft: draft,
                info: "The timer ran for \(HoursFormat.minutes(ran)). Check the time before it is logged; one entry holds at most 24 hours.",
                onSave: { edited in
                    await write {
                        let log = try await store.finishTimer(with: edited.logBody)
                        return logged(log)
                    }
                }
            )
        }
    }

    /// Runs a write from a sheet: the toast on success, the message for the sheet on failure.
    private func write(_ work: () async throws -> String) async -> String? {
        do {
            let message = try await work()
            toast = ToastMessage(text: message)
            savedTrigger += 1
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

/// One suggested entry: the event and its time; tap to change it before logging, Log to take it
/// as it is.
struct HoursSuggestionRow: View {
    let item: HoursSuggestion
    let busy: Bool
    let onOpen: () -> Void
    let onLog: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).lineLimit(1)
                        Text([HoursFormat.shortDay(item.date), HoursFormat.suggestionTime(item), item.location ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(HoursFormat.minutes(item.minutes))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Change the time or area before logging")

            Button(action: onLog) {
                Text("Log").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.green)
            .disabled(busy)
            .accessibilityLabel("Log \(item.title)")
        }
        .opacity(busy ? 0.5 : 1)
    }
}

/// One area of the week: time against its target, with a bar that turns green once it is met.
/// Areas without a target show their share of the busiest area, as on the web app.
struct HoursAreaRow: View {
    let row: HoursAreaTotal
    let busiest: Int

    private var color: Color { Color(hex: row.color) ?? .secondary }
    private var progress: Double? { HoursFormat.progress(row) }
    private var met: Bool { (progress ?? 0) >= 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 9, height: 9)
                Text(row.area)
                Spacer(minLength: 8)
                Text(HoursFormat.minutes(row.minutes))
                    .monospacedDigit()
                if let target = row.targetMinutes {
                    Text("of \(HoursFormat.minutes(target))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .lineLimit(1)
            ProgressView(value: progress ?? Double(row.minutes) / Double(max(1, busiest)))
                .tint(met ? .green : color.opacity(progress == nil ? 0.5 : 1))
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var text = "\(row.area), \(HoursFormat.minutes(row.minutes))"
        if let target = row.targetMinutes {
            text += " of \(HoursFormat.minutes(target))"
            if let progress { text += ", \(Int((progress * 100).rounded())) percent" }
        }
        return text
    }
}

/// One logged entry: area colour, note (or "No note"), area and tags, and the time.
struct HoursLogRow: View {
    let log: HoursLog
    let area: Area?
    let color: Color
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Circle().fill(area == nil ? Color.secondary.opacity(0.4) : color).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text((log.note ?? "").isEmpty ? "No note" : (log.note ?? ""))
                        .foregroundStyle((log.note ?? "").isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                    let meta = [area?.name ?? "No area"] + log.tags
                    Text(meta.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(HoursFormat.minutes(log.minutes))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the entry")
    }
}
