import SwiftUI

/// Builds a module's store when its screen opens and hands it to the content:
///
///     StoreHost(TasksStore.init) { store in TasksScreen(store: store) }
///
/// The store lives as long as the screen is on the navigation stack.
struct StoreHost<Store: AnyObject, Content: View>: View {
    @Environment(API.self) private var api
    @State private var store: Store?
    private let make: (API) -> Store
    private let content: (Store) -> Content

    init(_ make: @escaping (API) -> Store, @ViewBuilder content: @escaping (Store) -> Content) {
        self.make = make
        self.content = content
    }

    var body: some View {
        if let store {
            content(store)
        } else {
            Color.clear.onAppear { store = make(api) }
        }
    }
}
