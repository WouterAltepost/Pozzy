import SwiftUI

@main
struct PozzyApp: App {
    @State private var auth: Auth
    private let api: API

    init() {
        let config = AppConfig.load()
        let auth = Auth(config: config)
        auth.restore()
        _auth = State(initialValue: auth)
        api = API(base: config.apiBase, auth: auth)
    }

    var body: some Scene {
        WindowGroup {
            RootView(api: api)
                .environment(auth)
        }
    }
}

/// Signed out shows the login; signed in builds fresh stores, so nothing from a previous
/// session survives a sign out.
struct RootView: View {
    let api: API
    @Environment(Auth.self) private var auth

    var body: some View {
        switch auth.state {
        case .restoring:
            Color(.systemGroupedBackground).ignoresSafeArea()
        case .signedOut:
            LoginView()
        case .signedIn:
            SignedInRoot(api: api)
        }
    }
}

struct SignedInRoot: View {
    let api: API
    @State private var habits: HabitsStore
    @State private var areas: AreasStore
    @State private var reviewToday: ReviewTodayStore

    init(api: API) {
        self.api = api
        _habits = State(initialValue: HabitsStore(api: api))
        _areas = State(initialValue: AreasStore(api: api))
        _reviewToday = State(initialValue: ReviewTodayStore(api: api))
    }

    var body: some View {
        MainTabView()
            .environment(api)
            .environment(habits)
            .environment(areas)
            .environment(reviewToday)
            .task { await areas.load() }
    }
}
