import SwiftUI

struct GoalStepView: View {
    @Bindable var viewModel: ProfileViewModel

    private var inheritanceBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.goal.inheritanceAmount },
            set: { viewModel.profile.goal.inheritanceAmount = max($0, 0) }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                RetirementTimingEditor(viewModel: viewModel)
                goalCard
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        .onAppear {
            // Someone who has seen this question has answered it. "Not sure yet" is the starting
            // answer so it never blocks them — and only a missing answer (nil) means "never asked".
            if viewModel.profile.goal.retirementIntent == nil {
                viewModel.profile.goal.retirementIntent = .notSure
            }
        }
    }

    // MARK: - What the money is for

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("WHAT SHOULD THE MONEY DO?").ottyEyebrow()
            OttySegmentedToggle(
                selection: $viewModel.profile.goal.goalType,
                options: GoalType.allCases.map { ($0, $0.rawValue) }
            )

            if viewModel.profile.goal.goalType == .leaveInheritance {
                Divider()
                Text("AMOUNT TO LEAVE").ottyEyebrow()
                LiveCurrencyField(placeholder: "0", value: inheritanceBinding)
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
            }

            Text("Ages and life expectancy are set in the Household step.")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
        }
        .ottyCard()
    }
}
