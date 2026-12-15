import SwiftUI

#if DEBUG
// Debug-only: swap the whole plan for one of the test personas, so the app can be tried as Ana,
// Laurent or Denise. The person's own plan is kept as a saved scenario first.

extension ProfileViewModel {
    static let ownPlanScenarioName = "My plan (before sample personas)"

    private static func householdKey(_ p: FinancialProfile) -> [String] {
        p.household.people.map { "\($0.name)-\($0.currentAge)" }
    }

    /// True when the current plan is one of the sample personas: same people and the same accounts.
    /// Balances aren't compared, so a sample stays a sample after a check-in.
    func isShowingSamplePersona() -> Bool {
        OttyPersona.allCases.contains { persona in
            let sample = persona.profile()
            return Self.householdKey(sample) == Self.householdKey(profile)
                && sample.assets.map(\.name) == profile.assets.map(\.name)
        }
    }

    func loadSamplePersona(_ persona: OttyPersona) {
        // Keep the person's own plan, unless what's on screen is already a sample. An older copy of
        // the same household is replaced; a different household is never thrown away.
        if hasCompletedOnboarding, !isShowingSamplePersona() {
            savedScenarios.removeAll { $0.name == Self.ownPlanScenarioName && Self.householdKey($0.profile) == Self.householdKey(profile) }
            savedScenarios.append(SavedScenario(name: Self.ownPlanScenarioName, profile: profile))
        }
        profile = persona.profile()
        hasCompletedOnboarding = true
        notifyDataChanged()
        save()
    }
}

struct SamplePersonasView: View {
    @Bindable var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var pending: OttyPersona? = nil

    var body: some View {
        List {
            Section {
                ForEach(OttyPersona.allCases) { persona in
                    Button {
                        pending = persona
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(persona.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(OttyTheme.textPrimary)
                            Text(persona.question)
                                .font(.subheadline)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } footer: {
                Text("Replaces your plan with this person's. Your own plan is saved first under Saved scenarios as \"\(ProfileViewModel.ownPlanScenarioName)\". Tap it there to switch back.")
            }
        }
        .navigationTitle("Sample personas")
        .alert(
            "Load \(pending?.name ?? "")?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
        ) {
            Button("Load") {
                if let persona = pending { viewModel.loadSamplePersona(persona) }
                pending = nil
                dismiss()
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            Text("Your own plan is saved as a scenario first, so you can switch back.")
        }
    }
}
#endif
