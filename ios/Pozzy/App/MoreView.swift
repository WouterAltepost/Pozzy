import SwiftUI

/// Every module that is not a tab, as rows with a coloured symbol tile (the Settings app
/// pattern), then Settings and the account.
struct MoreView: View {
    @Environment(Auth.self) private var auth
    @State private var confirmSignOut = false

    private let groups: [[AppModule]] = [
        [.agenda, .tasks, .goals, .review, .training],
        [.mail, .hours, .capture, .study, .notes],
        [.settings],
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.self) { group in
                    Section {
                        ForEach(group) { module in
                            NavigationLink(value: module) {
                                Label {
                                    Text(module.title)
                                } icon: {
                                    SymbolTile(symbol: module.symbol, color: module.color)
                                }
                            }
                        }
                    }
                }
                Section {
                    if let email = auth.email {
                        LabeledContent("Signed in as", value: email)
                    }
                    Button("Sign out", role: .destructive) { confirmSignOut = true }
                }
            }
            .navigationTitle("More")
            .navigationDestination(for: AppModule.self) { module in
                module.screen
            }
            .confirmationDialog("Sign out of Pozzy?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { Task { await auth.signOut() } }
            }
        }
    }
}
