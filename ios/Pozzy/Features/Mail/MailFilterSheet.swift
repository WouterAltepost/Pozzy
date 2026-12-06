import SwiftUI

/// Account, category, area, priority and reply, as grouped rows. Every change applies at once
/// (the inbox reloads behind the sheet); Done only closes it.
struct MailFilterSheet: View {
    @Bindable var store: MailStore
    @Environment(AreasStore.self) private var areas
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Account", selection: $store.filters.accountId) {
                        Text("All").tag(String?.none)
                        ForEach(store.accounts) { account in
                            Text(account.label).tag(String?.some(account.id))
                        }
                    }
                    Picker("Category", selection: $store.filters.category) {
                        Text("All").tag(String?.none)
                        ForEach(MailCategory.allCases) { category in
                            Text(category.title).tag(String?.some(category.rawValue))
                        }
                    }
                    Picker("Area", selection: $store.filters.areaId) {
                        Text("All").tag(String?.none)
                        ForEach(areas.areas) { area in
                            Text(area.name).tag(String?.some(area.id))
                        }
                    }
                }
                Section {
                    Picker("Priority", selection: $store.filters.priority) {
                        Text("Any").tag(Int?.none)
                        ForEach(MailPriority.allCases) { priority in
                            Text(priority.title).tag(Int?.some(priority.rawValue))
                        }
                    }
                    Picker("Reply", selection: $store.filters.reply) {
                        ForEach(MailReplyFilter.allCases) { reply in
                            Text(reply.title).tag(reply)
                        }
                    }
                }
                Section {
                    Button("Reset filters", role: .destructive) {
                        store.filters.resetSheet()
                    }
                    .disabled(store.filters.activeCount == 0)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
