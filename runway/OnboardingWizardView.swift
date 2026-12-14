import SwiftUI

struct OnboardingWizardView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var currentStep: Int = 0
    @State private var goingForward: Bool = true
    @State private var flowStage: FlowStage = .wizard
    @Environment(\.dismiss) private var dismiss

    private let totalSteps = 5

    private enum FlowStage {
        case wizard
        case analyzing
        case notificationPrompt
    }

    var body: some View {
        switch flowStage {
        case .analyzing:
            OnboardingCompletionView {
                flowStage = .notificationPrompt
            }
        case .notificationPrompt:
            NotificationPermissionPromptView(viewModel: viewModel) {
                // recordCheckInCompleted() already happened when "Finish"
                // was tapped on the last wizard step, before reaching this
                // screen — no need to call it again here.

                // Same reveal signal used after a regular check-in — but here
                // the count-up starts from 0, since this is the very first
                // time their plan exists at all, not an update to an
                // existing one.
                viewModel.homeRevealStartingBalance = 0
                viewModel.shouldAnimateHomeReveal = true
                viewModel.hasCompletedOnboarding = true
                viewModel.save()
            }
        case .wizard:
            ZStack {
                OttyBackgroundView()

                VStack(spacing: 0) {
                    OttyStepProgressBar(totalSteps: totalSteps, currentStep: currentStep)
                        .padding(.horizontal, 24)
                        .padding(.top, 12)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(stepTitle)
                            .font(OttyTheme.headline(28))
                            .foregroundStyle(OttyTheme.textPrimary)
                        Text(stepSubtitle)
                            .font(.system(size: 14))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                    stepContent
                        .id(currentStep)
                        .transition(.asymmetric(
                            insertion: .move(edge: goingForward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: goingForward ? .leading : .trailing).combined(with: .opacity)
                        ))
                        .animation(.easeInOut(duration: 0.5), value: currentStep)
                        .frame(maxHeight: .infinity)

                    HStack {
                        if currentStep > 0 {
                            Button {
                                goingForward = false
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    currentStep -= 1
                                }
                                viewModel.save()
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(OttyTheme.primary)
                        }
                        Spacer()
                        Button {
                            if currentStep == totalSteps - 1 {
                                let isFirstTimeSetup = !viewModel.hasCompletedOnboarding
                                viewModel.recordCheckInCompleted(forMonth: viewModel.currentMonthKey()) // onboarding captures a starting snapshot of TODAY, not last month — the one exception to the default
                                viewModel.save()
                                if isFirstTimeSetup {
                                    flowStage = .analyzing
                                } else {
                                    dismiss()
                                }
                            } else {
                                goingForward = true
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    currentStep += 1
                                }
                                viewModel.save()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(currentStep == totalSteps - 1 ? "Finish" : "Next")
                                Image(systemName: "chevron.right")
                            }
                            .frame(width: 130)
                        }
                        .buttonStyle(.ottyPrimary)
                    }
                    .padding(24)
                }
            }
        }
    }

    private var stepContent: some View {
        Group {
            switch currentStep {
            case 0:
                HouseholdStepView(viewModel: viewModel)
            case 1:
                AssetsStepView(viewModel: viewModel)
            case 2:
                IncomeStepView(viewModel: viewModel)
            case 3:
                SpendingStepView(viewModel: viewModel)
            default:
                GoalStepView(viewModel: viewModel)
            }
        }
    }

    private var stepTitle: String {
        switch currentStep {
        case 0: return "About your household"
        case 1: return "Your savings & investments"
        case 2: return "Income"
        case 3: return "Your spending"
        default: return "Your goal"
        }
    }

    private var stepSubtitle: String {
        switch currentStep {
        case 0: return "This helps Otty personalize your plan horizon."
        case 1: return "Total nest egg across all accounts — 401(k), IRAs, savings, investments."
        case 2: return "Social Security, pensions, rental income, or any regular income."
        case 3: return "How much do you spend per year?"
        default: return "When do you want to stop working, and what should this money do for you?"
        }
    }
}
