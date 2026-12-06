import SwiftUI

/// The Gmail accounts from `MAIL_ACCOUNTS_JSON`: one section per account with its switch and a
/// live login test, then Sync now. Switches apply at once, as on the web app.
struct SettingsMailView: View {
    let store: SettingsStore
    @State private var status: [String: String] = [:]
    @State private var testing: Set<String> = []
    @State private var syncing = false
    @State private var notice: String?
    @State private var toast: ToastMessage?
    @State private var tapTrigger = 0

    var body: some View {
        Form {
            if let accounts = store.mailAccounts {
                if accounts.isEmpty {
                    Section {
                        Text("No accounts configured")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(accounts) { account in
                    accountSection(account)
                }
                Section {
                    Button {
                        sync()
                    } label: {
                        if syncing {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Syncing")
                            }
                        } else {
                            Text("Sync now")
                        }
                    }
                    .disabled(syncing || !accounts.contains(where: \.enabled))
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let notice { Text(notice) }
                        Text("Accounts and app passwords come from MAIL_ACCOUNTS_JSON in the environment; passwords are never stored in the database. IMAP access is read-only. The sync also runs every 15 minutes.")
                    }
                }
            } else if let error = store.mailError {
                Section {
                    Text(error).foregroundStyle(.red)
                    Button("Try again") { Task { await store.loadMailAccounts() } }
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Mail accounts")
        .navigationBarTitleDisplayMode(.inline)
        .toast($toast)
        .sensoryFeedback(.selection, trigger: tapTrigger)
        .refreshable { await store.loadMailAccounts() }
        .task {
            if store.mailAccounts == nil { await store.loadMailAccounts() }
        }
    }

    private func accountSection(_ account: SettingsMailAccount) -> some View {
        Section {
            Toggle(isOn: Binding(get: { account.enabled }, set: { setEnabled(account, $0) })) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color(hex: account.color) ?? .secondary)
                        .frame(width: 12, height: 12)
                        .opacity(account.enabled ? 1 : 0.4)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SettingsFormat.accountName(account.email))
                            .lineLimit(1)
                        Text(account.email)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .accessibilityLabel("Sync \(account.email)")
            LabeledContent("Tag", value: account.label)
            HStack(spacing: 12) {
                statusText(account)
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if testing.contains(account.id) {
                    ProgressView()
                } else {
                    Button("Test") { test(account) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Test \(account.email)")
                }
            }
        }
    }

    @ViewBuilder
    private func statusText(_ account: SettingsMailAccount) -> some View {
        if let line = status[account.id] {
            Text(line)
                .foregroundStyle(line.hasPrefix("OK") ? Color.green : Color.red)
        } else if let error = account.lastError {
            Text(error)
                .foregroundStyle(.red)
                .lineLimit(3)
        } else if let synced = account.lastSyncedAt {
            Text("Synced \(SettingsFormat.when(synced))")
                .foregroundStyle(.secondary)
        } else {
            Text("Never synced")
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

    private func setEnabled(_ account: SettingsMailAccount, _ enabled: Bool) {
        tapTrigger += 1
        Task {
            do {
                try await store.setEnabled(account, enabled)
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    private func test(_ account: SettingsMailAccount) {
        testing.insert(account.id)
        status[account.id] = nil
        Task {
            do {
                status[account.id] = try await store.test(account)
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                status[account.id] = "Failed: \(error.localizedDescription)"
            }
            testing.remove(account.id)
        }
    }

    private func sync() {
        syncing = true
        notice = nil
        Task {
            do {
                let text = try await store.syncMail()
                notice = text
                toast = ToastMessage(text: text)
            } catch is CancellationError {
            } catch APIError.signedOut {
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
            syncing = false
        }
    }
}
