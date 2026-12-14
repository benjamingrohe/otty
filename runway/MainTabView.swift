import SwiftUI

struct MainTabView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(viewModel: viewModel)
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

            InsightsView(viewModel: viewModel)
                .tabItem { Label("Insights", systemImage: "chart.bar.fill") }
                .tag(1)

            ProfileView(viewModel: viewModel)
                .tabItem { Label("Profile", systemImage: "person.fill") }
                .tag(2)

            LifeEventsView(viewModel: viewModel)
                .tabItem { Label("Life Events", systemImage: "calendar.badge.clock") }
                .tag(3)
        }
        .tint(OttyTheme.primary)
        .onChange(of: viewModel.pendingTabSelection) { _, newValue in
            if let newValue {
                selectedTab = newValue
                viewModel.pendingTabSelection = nil
            }
        }
    }
}
