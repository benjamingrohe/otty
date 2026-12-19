import SwiftUI

struct ContentView: View {
    @State private var viewModel = ProfileViewModel()
    @State private var isLoading = true
    @State private var hasStartedOnboarding = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if isLoading {
                LaunchLoadingView {
                    withAnimation(.easeInOut(duration: 0.4)) {
                        isLoading = false
                    }
                }
                .transition(.opacity)
            } else if viewModel.hasCompletedOnboarding {
                MainTabView(viewModel: viewModel)
                    .transition(.opacity)
            } else if !hasStartedOnboarding {
                WelcomeView {
                    withAnimation(.easeInOut(duration: 0.4)) {
                        hasStartedOnboarding = true
                    }
                }
                .transition(.opacity)
            } else {
                OnboardingWizardView(viewModel: viewModel)
                    .transition(.opacity)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                viewModel.save()
            } else {
                // The widget may have logged spending while Otty was in the background.
                viewModel.spendLog.reload()
            }
        }
        // Links from the widget: otty://week opens "Log spending", otty://plan opens Home.
        .onOpenURL { url in
            guard viewModel.hasCompletedOnboarding else { return }
            viewModel.spendLog.reload()
            viewModel.pendingTabSelection = 0
            if url.host == "week" { viewModel.pendingOpenWeek = true }
        }
        .alert("We couldn't load your saved plan", isPresented: $viewModel.loadFailedWithCorruptData) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Your data hasn't been lost or overwritten — it's still safely on your device. To protect it, the app won't save any changes until this is resolved. Please reach out via Feedback in your Profile tab so we can help recover it.")
        }
    }
}
