import SwiftUI

/// Agenda: one day at a time in the style of Calendar's list. The week strip on top moves
/// between days (and weeks), all-day items come first, then events and scheduled tasks in time
/// order with a red line at the current time. The sync status and Sync now sit at the bottom.
/// Everything renders from the server's copy of iCloud, so the screen works without an account.
struct AgendaRootView: View {
    var body: some View {
        StoreHost(AgendaStore.init) { store in
            AgendaScreen(store: store)
        }
        .navigationTitle("Agenda")
    }

    /// Why new events cannot be saved right now, or nil when they can.
    static func blockedReason(_ store: AgendaStore) -> String? {
        guard store.accountLoaded else { return nil }
        guard let account = store.account else {
            return "No calendar is connected, so Pozzy cannot write events to iCloud. Set ICLOUD_USERNAME and ICLOUD_APP_PASSWORD on the server."
        }
        if !account.enabled { return "Calendar sync is off in Settings, so Pozzy cannot write events to iCloud." }
        return nil
    }
}

private enum AgendaTimedRow: Identifiable {
    case item(AgendaDayItem)
    case now

    var id: String {
        switch self {
        case .item(let item): item.id
        case .now: "now"
        }
    }
}

private enum AgendaFormTarget: Identifiable {
    case create(Day)
    case edit(AgendaEvent)

    var id: String {
        switch self {
        case .create(let day): "new-\(day.iso)"
        case .edit(let event): "edit-\(event.id)"
        }
    }
}

struct AgendaScreen: View {
    let store: AgendaStore

    @Environment(\.scenePhase) private var scenePhase
    @State private var formTarget: AgendaFormTarget?
    @State private var pickingDate = false
    @State private var pendingDelete: AgendaEvent?
    @State private var toast: ToastMessage?
    @State private var savedTrigger = 0
    @State private var now = Date.now

    private var day: Day { store.selectedDay }

    var body: some View {
        content
            .navigationTitle("Agenda")
            .toolbar { toolbar }
            .toast($toast)
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .task {
                // Keep the now line where it belongs while the screen is open.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    now = .now
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    now = .now
                    Task { await store.refreshOnForeground() }
                }
            }
            .sensoryFeedback(.success, trigger: savedTrigger)
            .sheet(item: $formTarget) { target in form(for: target) }
            .sheet(isPresented: $pickingDate) { datePicker }
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load the agenda", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    // MARK: - List

    private var list: some View {
        let items = store.items(on: day)
        let allDay = items.filter(\.isAllDay)
        let timed = items.filter { !$0.isAllDay }
        return List {
            Section {
                AgendaWeekStrip(selected: day, today: store.today, hasItems: store.hasItems(on:)) { picked in
                    Task { await store.select(picked) }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 10, trailing: 4))
            }

            if store.isWeekPending {
                Section {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
                }
            } else if items.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No events",
                        systemImage: "calendar",
                        description: Text(emptyText)
                    )
                }
            } else {
                if !allDay.isEmpty {
                    Section {
                        ForEach(allDay) { item in row(item) }
                    }
                }
                if !timed.isEmpty {
                    Section {
                        ForEach(timedRows(timed)) { entry in
                            switch entry {
                            case .item(let item): row(item)
                            case .now: nowLine
                            }
                        }
                    }
                }
            }

            syncSection
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    private var emptyText: String {
        if store.accountLoaded && store.account == nil {
            return "No calendar is connected, so only scheduled tasks show here."
        }
        return day == store.today ? "Nothing on today." : "Nothing on \(AgendaFormat.shortDay(day))."
    }

    private var nowLine: some View {
        AgendaNowLine(now: now)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .frame(height: 14)
    }

    /// The timed items, with the now line on today before the first item that has not started.
    private func timedRows(_ timed: [AgendaDayItem]) -> [AgendaTimedRow] {
        var rows = timed.map(AgendaTimedRow.item)
        if day == store.today {
            rows.insert(.now, at: timed.firstIndex { $0.start > now } ?? timed.count)
        }
        return rows
    }

    @ViewBuilder
    private func row(_ item: AgendaDayItem) -> some View {
        switch item.source {
        case .event(let event):
            NavigationLink {
                AgendaEventDetailView(store: store, initial: event) { message in
                    toast = ToastMessage(text: message)
                    savedTrigger += 1
                }
            } label: {
                AgendaItemRow(item: item)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !event.isRecurring {
                    Button { pendingDelete = event } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(.red)
                    Button { formTarget = .edit(event) } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(.gray)
                }
            }
            .contextMenu {
                if event.isRecurring {
                    Text("Repeating events are changed in Calendar on your iPhone")
                } else {
                    Button { formTarget = .edit(event) } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) { pendingDelete = event } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            // On the row, so the iOS 26 popover points at the event being deleted.
            .confirmationDialog(
                "Delete this event?",
                isPresented: Binding(get: { pendingDelete?.id == event.id }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete Event", role: .destructive) { delete(event) }
            } message: {
                Text("\u{201C}\(event.title)\u{201D} is removed from iCloud as well.")
            }
        case .task(let task):
            NavigationLink {
                AgendaTaskDetailView(task: task)
            } label: {
                AgendaItemRow(item: item)
            }
        }
    }

    // MARK: - Sync

    private var syncSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: syncSymbol.name)
                    .foregroundStyle(syncSymbol.color)
                    .font(.body)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AgendaFormat.syncStatus(store.account, today: store.today))
                    if let error = store.account?.lastSyncError, !error.isEmpty {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .lineLimit(3)
                    }
                }
                Spacer(minLength: 8)
                if store.isSyncing {
                    ProgressView()
                } else if store.account != nil {
                    Button("Sync Now") { sync() }
                        .buttonStyle(.borderless)
                        .fixedSize()
                }
            }
        } footer: {
            if let message = store.syncMessage {
                Text(message).foregroundStyle(store.syncFailed ? Color.red : Color.secondary)
            } else if store.accountLoaded && store.account == nil {
                Text("The agenda shows a copy of your iCloud calendar kept on the server. Connect the iCloud account to fill it and to add events.")
            }
        }
    }

    private var syncSymbol: (name: String, color: Color) {
        guard let account = store.account else { return ("icloud.slash", .secondary) }
        if let error = account.lastSyncError, !error.isEmpty { return ("exclamationmark.icloud", .red) }
        if account.lastSyncedAt == nil || !account.enabled { return ("icloud", .secondary) }
        return ("checkmark.icloud", .green)
    }

    private func sync() {
        Task {
            await store.sync()
            if store.syncFailed {
                toast = ToastMessage(text: store.syncMessage ?? "Sync failed", isError: true)
            } else {
                toast = ToastMessage(text: "Calendar synced")
            }
        }
    }

    // MARK: - Toolbar, sheets, actions

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Today") { Task { await store.select(store.today) } }
                .disabled(day == store.today)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { pickingDate = true } label: {
                    Label("Go to Date", systemImage: "calendar")
                }
                Button { sync() } label: {
                    Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(store.account == nil || store.isSyncing)
            } label: {
                Label("Agenda options", systemImage: "ellipsis")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { formTarget = .create(day) } label: {
                Label("New event", systemImage: "plus")
            }
        }
    }

    @ViewBuilder
    private func form(for target: AgendaFormTarget) -> some View {
        switch target {
        case .create(let day):
            AgendaEventForm(
                event: nil,
                day: day,
                today: store.today,
                calendars: store.account?.selectedCalendars ?? [],
                defaultCalendarUrl: store.account?.writeCalendarUrl,
                calendarName: nil,
                blockedReason: AgendaRootView.blockedReason(store),
                onSave: { body in
                    do {
                        let event = try await store.create(body)
                        toast = ToastMessage(text: "Added \u{201C}\(event.title)\u{201D}")
                        savedTrigger += 1
                        let eventDay = Day(event.start)
                        if eventDay != store.selectedDay { await store.select(eventDay) }
                        return nil
                    } catch {
                        return AgendaFormat.message(for: error)
                    }
                },
                onDelete: nil
            )
        case .edit(let event):
            AgendaEventForm(
                event: event,
                day: Day(event.start),
                today: store.today,
                calendars: store.account?.selectedCalendars ?? [],
                defaultCalendarUrl: nil,
                calendarName: store.account?.calendarName(event.calendarUrl),
                blockedReason: AgendaRootView.blockedReason(store),
                onSave: { body in
                    do {
                        let saved = try await store.update(event, with: body)
                        toast = ToastMessage(text: "Saved \u{201C}\(saved.title)\u{201D}")
                        savedTrigger += 1
                        return nil
                    } catch {
                        return AgendaFormat.message(for: error)
                    }
                },
                onDelete: {
                    do {
                        try await store.delete(event)
                        toast = ToastMessage(text: "Deleted \u{201C}\(event.title)\u{201D}")
                        return nil
                    } catch {
                        return AgendaFormat.message(for: error)
                    }
                }
            )
        }
    }

    private var datePicker: some View {
        NavigationStack {
            DatePicker(
                "Date",
                selection: Binding(
                    get: { day.date },
                    set: { picked in
                        pickingDate = false
                        Task { await store.select(Day(picked)) }
                    }
                ),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .environment(\.timeZone, Calendar.pozzy.timeZone)
            .environment(\.calendar, Calendar.pozzy)
            .environment(\.locale, Locale(identifier: "en_GB"))
            .padding(.horizontal)
            .frame(maxHeight: .infinity, alignment: .top)
            .navigationTitle("Go to Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { pickingDate = false }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Today") {
                        pickingDate = false
                        Task { await store.select(store.today) }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func delete(_ event: AgendaEvent) {
        Task {
            do {
                try await store.delete(event)
                toast = ToastMessage(text: "Deleted \u{201C}\(event.title)\u{201D}")
                savedTrigger += 1
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: AgendaFormat.message(for: error), isError: true)
            }
        }
    }
}
