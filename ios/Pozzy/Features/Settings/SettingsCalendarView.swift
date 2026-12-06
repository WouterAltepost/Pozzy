import SwiftUI

/// The iCloud calendar: which calendars sync, where Pozzy writes new events, the area each
/// calendar's hours count for, and Discover and Sync now. The selection is a draft saved with
/// Save in the navigation bar, as the web app's Save calendars.
struct SettingsCalendarView: View {
    struct Draft: Equatable {
        var selected: Set<String> = []
        var writeURL = ""
        var enabled = true
        var areas: [String: String] = [:]
    }

    let store: SettingsStore
    @Environment(AreasStore.self) private var areas
    @State private var draft = Draft()
    @State private var saved: Draft?
    @State private var saving = false
    @State private var busy = false
    @State private var message: String?
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0

    private var account: SettingsCalendarAccount? { store.calendarAccount }
    private var calendars: [SettingsCalendar] { account?.knownCalendars ?? [] }

    var body: some View {
        Form {
            accountSection
            if let account {
                calendarsSection
                if calendars.contains(where: { draft.selected.contains($0.url) }) {
                    areasSection
                }
                actionsSection(account)
            }
        }
        .navigationTitle("iCloud calendar")
        .navigationBarTitleDisplayMode(.inline)
        .settingsEditing(dirty: account != nil && saved != nil && draft != saved, saving: saving, save: save)
        .toast($toast)
        .sensoryFeedback(.selection, trigger: tapTrigger)
        .refreshable { await store.loadCalendar() }
        .task {
            if !store.calendarLoaded { await store.loadCalendar() }
            fill()
        }
        .onChange(of: store.calendarAccount) { refill() }
    }

    // MARK: - Sections

    private var accountSection: some View {
        Section {
            if let account {
                LabeledContent(account.name, value: account.username)
                Toggle("Sync", isOn: $draft.enabled)
                LabeledContent("Last synced", value: account.lastSyncedAt.map { SettingsFormat.when($0) } ?? "Never")
            } else if store.calendarLoaded {
                Text("Not configured")
                    .foregroundStyle(.secondary)
            } else if store.calendarError == nil {
                ProgressView()
            }
        } header: {
            Text("Account")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let error = store.calendarError {
                    Text(error).foregroundStyle(.red)
                }
                if let error = account?.lastSyncError {
                    Text(error).foregroundStyle(.red)
                }
                if store.calendarLoaded && account == nil {
                    Text("Set ICLOUD_USERNAME and ICLOUD_APP_PASSWORD in the environment and restart the API.")
                }
            }
        }
    }

    private var calendarsSection: some View {
        Section {
            if calendars.isEmpty {
                Text("No calendars discovered yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(calendars) { calendar in
                    Toggle(calendar.name, isOn: Binding(
                        get: { draft.selected.contains(calendar.url) },
                        set: { on in
                            tapTrigger += 1
                            if on { draft.selected.insert(calendar.url) } else { draft.selected.remove(calendar.url) }
                        }
                    ))
                }
                Picker("New events go to", selection: $draft.writeURL) {
                    ForEach(calendars) { calendar in
                        Text(calendar.name).tag(calendar.url)
                    }
                }
            }
        } header: {
            Text("Calendars")
        } footer: {
            if !calendars.isEmpty {
                Text("The calendar that receives new events always syncs.")
            }
        }
    }

    private var areasSection: some View {
        Section {
            ForEach(calendars.filter { draft.selected.contains($0.url) || $0.url == draft.writeURL }) { calendar in
                Picker(calendar.name, selection: Binding(
                    get: { draft.areas[calendar.url] ?? "" },
                    set: { draft.areas[calendar.url] = $0.isEmpty ? nil : $0 }
                )) {
                    Text("None").tag("")
                    ForEach(areas.areas) { area in
                        Text(area.name).tag(area.id)
                    }
                }
            }
        } header: {
            Text("Area per calendar")
        } footer: {
            Text("Hours from a calendar's events count for this area in the suggestions on the Hours page.")
        }
    }

    private func actionsSection(_ account: SettingsCalendarAccount) -> some View {
        Section {
            Button(calendars.isEmpty ? "Discover calendars" : "Refresh calendar list") { discover() }
                .disabled(busy || saving)
            Button("Sync now") { sync() }
                .disabled(busy || saving || !account.enabled)
            if busy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Talking to iCloud")
                        .foregroundStyle(.secondary)
                }
            }
        } footer: {
            if let message {
                Text(message)
            } else if !account.enabled {
                Text("Sync is off for this account.")
            }
        }
    }

    // MARK: - Draft

    private func draft(from account: SettingsCalendarAccount) -> Draft {
        Draft(
            selected: Set(account.calendarUrls),
            writeURL: account.writeCalendarUrl ?? account.calendarUrls.first ?? account.knownCalendars.first?.url ?? "",
            enabled: account.enabled,
            areas: store.values?.calendarAreas ?? [:]
        )
    }

    private func fill() {
        guard saved == nil, let account else { return }
        draft = draft(from: account)
        saved = draft
    }

    /// The account changed on the server (discover, sync, save): take it over unless there
    /// are unsaved changes, which win.
    private func refill() {
        guard let account else { return }
        let fresh = draft(from: account)
        if saved == nil || draft == saved { draft = fresh }
        saved = fresh
    }

    // MARK: - Actions

    private func save() {
        let draft = self.draft
        saving = true
        message = nil
        Task {
            do {
                try await store.saveCalendar(urls: Array(draft.selected), writeURL: draft.writeURL.isEmpty ? nil : draft.writeURL, enabled: draft.enabled, areas: draft.areas)
                if let account = store.calendarAccount {
                    let fresh = self.draft(from: account)
                    self.draft = fresh
                    saved = fresh
                }
                message = "Saved. The next sync applies the selection."
                toast = ToastMessage(text: "Calendars saved.")
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
            saving = false
        }
    }

    private func discover() {
        busy = true
        message = nil
        Task {
            do {
                let count = try await store.discoverCalendars()
                message = "Found \(SettingsFormat.count(count, "calendar"))."
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                message = error.localizedDescription
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
            busy = false
        }
    }

    private func sync() {
        busy = true
        message = nil
        Task {
            do {
                let result = try await store.syncCalendar()
                message = result.message
                toast = ToastMessage(text: result.ok ? "Calendar synced." : result.message, isError: !result.ok)
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                message = error.localizedDescription
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
            busy = false
        }
    }
}
