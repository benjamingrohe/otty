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
            if newPhase == .active {
                viewModel.advanceAgesIfNeeded()
                // The widget may have logged spending while Otty was in the background.
                viewModel.spendLog.reload()
            } else {
                viewModel.save()
            }
        }
        // Links from the widget: otty://week opens "Log spending", otty://plan opens Home.
        .onOpenURL { url in
            guard viewModel.hasCompletedOnboarding else { return }
            viewModel.spendLog.reload()
            viewModel.pendingTabSelection = 0
            if url.host == "week" { viewModel.pendingOpenWeek = true }
        }
        .alert(
            viewModel.loadProblem == .restoredFromBackup ? "We restored your plan" : "We couldn't open your saved plan",
            isPresented: Binding(
                get: { viewModel.loadProblem != nil },
                set: { if !$0 { viewModel.loadProblem = nil } }
            ),
            presenting: viewModel.loadProblem
        ) { problem in
            switch problem {
            case .restoredFromBackup:
                Button("OK", role: .cancel) { }
            case .unreadable:
                Button("Send feedback") { FeedbackMail.open(subject: "Otty can't open my plan") }
                Button("Set up again") { viewModel.startOverKeepingDamagedFile() }
                Button("Not now", role: .cancel) { }
            }
        } message: { problem in
            switch problem {
            case .restoredFromBackup:
                Text("Your last save was damaged, so we opened the one before it. Please check that your latest changes are there.")
            case .unreadable:
                Text("Your file is still on this device and nothing has been overwritten. Send us feedback and we'll help you get it back, or set up again: we keep the old file either way. Until then, changes aren't saved.")
            }
        }
    }
}
