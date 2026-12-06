import SwiftUI

/// Mail behind the More tab: the unified inbox of every account.
struct MailRootView: View {
    var body: some View {
        StoreHost(MailStore.init) { store in
            MailInboxView(store: store)
        }
        .navigationTitle("Mail")
    }
}

/// The inbox: Inbox, Handled or All, a search field, the filter sheet and Sync now in the bar.
/// Swipe right marks an email handled (with Undo), swipe left makes a task. There is no delete,
/// archive or reply anywhere: Pozzy never writes to the mailbox.
struct MailInboxView: View {
    @Bindable var store: MailStore

    @State private var toast: ToastMessage?
    @State private var showFilters = false
    @State private var commitTrigger = 0
    @Environment(\.openURL) private var openURL

    var body: some View {
        content
            .navigationTitle("Mail")
            .searchable(text: $store.filters.search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .onSubmit(of: .search) { Task { await store.load() } }
            .onChange(of: store.filters) { old, new in
                if old.search != new.search {
                    store.searchChanged()
                } else {
                    Task { await store.load() }
                }
            }
            .toolbar { toolbar }
            .sheet(isPresented: $showFilters) {
                MailFilterSheet(store: store)
            }
            .navigationDestination(for: MailMessage.self) { email in
                MailDetailView(store: store, initial: email)
            }
            .toast($toast)
            .sensoryFeedback(.success, trigger: commitTrigger)
            .task {
                if !store.hasLoaded { await store.load() }
            }
    }

    /// The line under the large title, as on the web app. Not a navigation subtitle: that
    /// turns the large title into a small inline one.
    private var summary: String {
        if store.isSyncing { return "Checking for mail…" }
        guard let counts = store.counts else { return "" }
        return "\(counts.unhandled) unhandled, \(counts.needsReply) need a reply"
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load mail", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private var list: some View {
        List {
            Section {
                if !summary.isEmpty {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 2, trailing: 4))
                }
                Picker("Show", selection: $store.filters.mode) {
                    ForEach(MailMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                if store.filters.activeCount > 0 {
                    HStack {
                        Text("\(store.filters.activeCount) \(store.filters.activeCount == 1 ? "filter" : "filters") on")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Clear") { store.filters.resetSheet() }
                            .buttonStyle(.borderless)
                    }
                    .font(.subheadline)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
            }
            .listSectionSpacing(.compact)

            if let error = store.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if store.emails.isEmpty {
                Section { emptyState }
            } else {
                Section {
                    ForEach(store.emails) { email in
                        NavigationLink(value: email) {
                            MailRow(email: email)
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { setHandled(email, !email.handled) } label: {
                                Label(email.handled ? "Unhandle" : "Handled", systemImage: email.handled ? "arrow.uturn.backward" : "checkmark")
                            }
                            .tint(email.handled ? .gray : .green)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button { createTask(email) } label: {
                                Label("Task", systemImage: "checklist")
                            }
                            .tint(.orange)
                        }
                        .contextMenu {
                            Button { setHandled(email, !email.handled) } label: {
                                if email.handled {
                                    Label("Mark unhandled", systemImage: "arrow.uturn.backward")
                                } else {
                                    Label("Mark handled", systemImage: "checkmark")
                                }
                            }
                            Button { createTask(email) } label: {
                                Label("Create task", systemImage: "checklist")
                            }
                            if let link = email.gmailLink {
                                Button { openURL(link) } label: {
                                    Label("Open in Gmail", systemImage: "arrow.up.forward.app")
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await store.load() }
    }

    @ViewBuilder
    private var emptyState: some View {
        let search = store.filters.search.trimmingCharacters(in: .whitespaces)
        if !search.isEmpty {
            ContentUnavailableView.search(text: search)
        } else if store.accounts.isEmpty {
            ContentUnavailableView(
                "No mail yet",
                systemImage: "tray",
                description: Text("No mail accounts are set up. Accounts are managed in Settings.")
            )
        } else {
            ContentUnavailableView(
                store.filters.mode == .inbox && store.filters.activeCount == 0 ? "Inbox zero" : "No emails match",
                systemImage: store.filters.mode == .inbox && store.filters.activeCount == 0 ? "checkmark.circle" : "tray",
                description: Text(store.filters.activeCount > 0 ? "Change the filters or sync." : "Nothing left to handle. Sync to check for new mail.")
            )
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { showFilters = true } label: {
                Image(systemName: store.filters.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel(store.filters.activeCount > 0 ? "Filters, \(store.filters.activeCount) on" : "Filters")

            Button { sync() } label: {
                if store.isSyncing {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .disabled(store.isSyncing)
            .accessibilityLabel("Sync now")
        }
    }

    // MARK: - Actions

    private func setHandled(_ email: MailMessage, _ handled: Bool) {
        commitTrigger += 1
        Task {
            do {
                _ = try await store.setHandled(email, handled)
                toast = ToastMessage(text: handled ? "Marked handled" : "Marked unhandled", undo: { undoHandled(email) })
            } catch {
                show(error)
            }
        }
    }

    private func undoHandled(_ email: MailMessage) {
        Task {
            do {
                try await store.undoHandled(email)
            } catch {
                show(error)
            }
        }
    }

    private func createTask(_ email: MailMessage) {
        commitTrigger += 1
        Task {
            do {
                let result = try await store.createTask(email)
                toast = ToastMessage(text: result.created ? "Task “\(result.task.title)” created." : "A task already existed for this email.")
            } catch {
                show(error)
            }
        }
    }

    private func sync() {
        Task {
            do {
                let result = try await store.sync()
                toast = ToastMessage(text: MailFormat.syncSummary(result), isError: result.accounts.contains { $0.error != nil })
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        if error is CancellationError || (error as? APIError) == .signedOut { return }
        toast = ToastMessage(text: error.localizedDescription, isError: true)
    }
}
