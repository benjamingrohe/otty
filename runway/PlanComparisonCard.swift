import SwiftUI

/// The plan next to a what-if: what's left at the end, or when the money runs out. The plan's side
/// is the same number Home shows, and the difference is worded the same as on the Explore list.
struct PlanComparisonCard: View {
    let planResult: ProjectionResult
    let whatIfName: String
    let whatIfResult: ProjectionResult
    let household: Household
    /// False while nothing has been changed yet: there is no difference to describe.
    let isChanged: Bool
    let statusMessage: String?

    private var currentAge: Int { household.people.first?.currentAge ?? household.simulationStartAge }
    private var endAge: Int { household.people.first?.lifeExpectancy ?? 85 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Left at \(endAge)").ottyEyebrow()
            HStack {
                side(title: "Your plan", result: planResult, color: OttyTheme.textPrimary, alignment: .leading)
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                Spacer()
                side(title: whatIfName, result: whatIfResult, color: OttyTheme.chartWhatIf, alignment: .trailing)
            }

            if isChanged {
                let (difference, isWorse) = ExploringCalculator.compare(base: planResult, scenario: whatIfResult, currentAge: currentAge, endAge: endAge)
                Text(difference)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isWorse ? OttyTheme.warning : OttyTheme.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private func side(title: String, result: ProjectionResult, color: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(OttyTheme.textSecondary)
            if let runOut = result.yearsUntilMoneyRunsOut {
                Text("Runs out at \(currentAge + runOut)")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.warning)
            } else {
                Text(PlanStateCalculator.compactMoney(max(result.endingBalance, 0)))
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(color)
            }
        }
    }
}
