import SwiftUI

struct MainTabView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(viewModel: viewModel)
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

            // Home: how am I doing? Plan: what do I expect to happen? Explore: what if…?
            // Me: what does the plan run on?
            PlanTimelineView(viewModel: viewModel)
                .tabItem { Label("Plan", systemImage: "calendar") }
                .tag(1)

            ExploreView(viewModel: viewModel)
                .tabItem { Label("Explore", systemImage: "sparkles") }
                .tag(2)

            ProfileView(viewModel: viewModel)
                .tabItem { Label("Me", systemImage: "person.fill") }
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
