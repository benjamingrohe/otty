import SwiftUI

/// The "when do you want to stop working?" question: three answers and, for a specific age, a stepper.
/// Shared by onboarding (GoalStepView) and Home (the one-time prompt and the "change target" sheet), so
/// the question is worded and behaves the same wherever it's asked.
struct RetirementTimingEditor: View {
    @Bindable var viewModel: ProfileViewModel

    private var household: Household { viewModel.profile.household }
    private var ageRange: ClosedRange<Int> { household.retirementAgeRange }
    private var currentAge: Int { household.people.first?.currentAge ?? household.simulationStartAge }

    /// The stored target, pulled back inside the sensible range — ages may have been edited since it
    /// was chosen.
    private var targetAge: Int {
        let stored = viewModel.profile.goal.targetRetirementAge ?? 67
        return min(max(stored, ageRange.lowerBound), ageRange.upperBound)
    }

    private var yearsAwayText: String {
        let years = targetAge - currentAge
        guard years > 0 else { return "That's right now." }
        let year = Calendar.current.component(.year, from: Date()) + years
        return "That's \(years) \(years == 1 ? "year" : "years") from now — \(year)."
    }

    /// Who the target is for, in a couple. Nil for one-person households.
    private var coupleNote: String? {
        guard household.type == .couple else { return nil }
        let name = household.people.first?.name.trimmingCharacters(in: .whitespaces) ?? ""
        let who = (name.isEmpty || name == "Me") ? "you" : name
        return "This is for \(who). Any income your partner earns stays as you've entered it."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WHEN DO YOU WANT TO STOP WORKING?").ottyEyebrow()

            ForEach(RetirementIntent.allCases) { option in
                TimingOptionRow(
                    option: option,
                    isSelected: viewModel.profile.goal.retirementIntent == option
                ) {
                    select(option)
                }
            }

            if viewModel.profile.goal.retirementIntent == .atAge {
                Divider()
                targetAgeControl
            }
        }
        .ottyCard()
    }

    private var targetAgeControl: some View {
        VStack(spacing: 8) {
            HStack(spacing: 24) {
                ageStepButton(systemName: "minus.circle.fill", label: "Earlier", isEnabled: targetAge > ageRange.lowerBound) {
                    setTargetAge(targetAge - 1)
                }
                Text("\(targetAge)")
                    .font(.system(size: 44, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .frame(minWidth: 80)
                    .contentTransition(.numericText())
                ageStepButton(systemName: "plus.circle.fill", label: "Later", isEnabled: targetAge < ageRange.upperBound) {
                    setTargetAge(targetAge + 1)
                }
            }

            Text(yearsAwayText)
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)

            if let coupleNote {
                Text(coupleNote)
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func ageStepButton(systemName: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 34))
                .foregroundStyle(isEnabled ? OttyTheme.primary : OttyTheme.primary.opacity(0.25))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private func select(_ option: RetirementIntent) {
        withAnimation(.easeInOut(duration: 0.2)) {
            viewModel.profile.goal.retirementIntent = option
            if option == .atAge {
                // Start from the stored age if there is one (re-selecting shouldn't lose it), else 67.
                viewModel.profile.goal.targetRetirementAge = targetAge
            }
        }
    }

    private func setTargetAge(_ age: Int) {
        withAnimation(.easeInOut(duration: 0.15)) {
            viewModel.profile.goal.targetRetirementAge = min(max(age, ageRange.lowerBound), ageRange.upperBound)
        }
    }

}

// MARK: - One selectable answer

private struct TimingOptionRow: View {
    let option: RetirementIntent
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? OttyTheme.primary : OttyTheme.textSecondary.opacity(0.6))

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text(option.subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(OttyTheme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? OttyTheme.primary.opacity(0.08) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? OttyTheme.primary.opacity(0.5) : Color.black.opacity(0.08), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }
}
