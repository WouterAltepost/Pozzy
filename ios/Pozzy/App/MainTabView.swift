import SwiftUI

enum AppTab: Hashable {
    case today, habits, overview, more
}

/// Today, Habits, Overview and More, as on the web app's phone layout. Each tab owns its
/// navigation stack.
struct MainTabView: View {
    @State private var selection: AppTab = .today

    var body: some View {
        TabView(selection: $selection) {
            Tab("Today", systemImage: "sun.max", value: AppTab.today) {
                TodayView()
            }
            Tab("Habits", systemImage: "flame", value: AppTab.habits) {
                NavigationStack { HabitsRootView() }
            }
            Tab("Overview", systemImage: "square.grid.2x2", value: AppTab.overview) {
                NavigationStack { OverviewRootView() }
            }
            Tab("More", systemImage: "ellipsis", value: AppTab.more) {
                MoreView()
            }
        }
    }
}
