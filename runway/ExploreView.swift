import SwiftUI

// MARK: - Explore tab: every what-if in one place

/// Try changes without touching the plan. Every what-if is shown as a difference from the plan,
/// never with its own verdict. Three ways in: a life change, quick sliders, and "Can I afford this?".
struct ExploreView: View {
    @Bindable var viewModel: ProfileViewModel

    @State private var items: [ExploringItem] = []
    @State private var scenarioWizardContext: ScenarioEditorContext? = nil
    @State private var presentedScenario: LifeScenario? = nil
    @State private var showingPlanDetail = false

    private var plan: PlanStateSummary? { viewModel.homeAnalysis?.planState }

    var body: some View {
        NavigationStack {
            ZStack {
                OttyBackgroundView()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("What if…").ottyEyebrow()
                            Text("Explore")
                                .font(OttyTheme.headline(30))
                                .foregroundStyle(OttyTheme.textPrimary)
                        }
                        .padding(.top, 8)

                        if let plan {
                            planBanner(plan)
                        }

                        if !items.isEmpty {
                            section("Your what-ifs") {
                                ForEach(items) { item in
                                    Button {
                                        presentedScenario = viewModel.profile.savedLifeScenarios.first { $0.id == item.id }
                                    } label: {
                                        ExploringRow(item: item)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if !suggestions.isEmpty {
                            section("Suggested for your plan") {
                                ForEach(suggestions) { suggestion in
                                    Button { showingPlanDetail = true } label: {
                                        SuggestedRow(suggestion: suggestion)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        section("Start a new what-if") {
                            HStack(spacing: 10) {
                                Button { scenarioWizardContext = .add } label: {
                                    StartTile(title: "Life change", subtitle: "Move, career break, new income", systemImage: "sparkles")
                                }
                                .buttonStyle(.plain)
                                NavigationLink {
                                    WhatIfExplorerView(viewModel: viewModel)
                                } label: {
                                    StartTile(title: "Quick try", subtitle: quickTrySubtitle, systemImage: "slider.horizontal.3")
                                }
                                .buttonStyle(.plain)
                            }
                            // Both tiles as tall as the taller one.
                            .fixedSize(horizontal: false, vertical: true)
                            NavigationLink {
                                AffordabilityCheckView(viewModel: viewModel)
                            } label: {
                                StartTile(title: "Can I afford this?", subtitle: "A one-off purchase", systemImage: "cart")
                            }
                            .buttonStyle(.plain)
                        }

                        Text("Nothing here changes your plan until you choose to.")
                            .font(.system(size: 13))
                            .foregroundStyle(OttyTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                    .padding()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: viewModel.profileFingerprint) {
                let profile = viewModel.planProfile
                let endAge = plan?.endAge ?? (profile.household.people.first?.lifeExpectancy ?? 85)
                items = await Task.detached(priority: .userInitiated) {
                    ExploringCalculator.summarize(profile: profile, endAge: endAge, limit: Int.max)
                }.value
            }
            .sheet(item: $scenarioWizardContext) { context in
                ScenarioWizardView(viewModel: viewModel, context: context) { newScenario in
                    scenarioWizardContext = nil
                    presentedScenario = newScenario
                }
            }
            .sheet(isPresented: $showingPlanDetail) {
                if let plan {
                    PlanDetailSheet(summary: plan, viewModel: viewModel)
                }
            }
            .navigationDestination(item: $presentedScenario) { scenario in
                ScenarioDetailView(viewModel: viewModel, scenario: scenario)
            }
        }
    }

    // MARK: Parts

    /// Only names what the Quick try screen will actually offer.
    private var quickTrySubtitle: String {
        var levers = ["Stop age", "spending"]
        if viewModel.profile.country == .unitedStates { levers.append("Social Security") }
        if viewModel.profile.assets.contains(where: { $0.category == .realEstate }) { levers.append("home sale") }
        return levers.joined(separator: ", ")
    }

    private func planBanner(_ plan: PlanStateSummary) -> some View {
        let card = PlanStateCard(summary: plan, goal: viewModel.profile.goal)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Your plan")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
            Text(card.headline)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
            if plan.state != .notSupported {
                Text("Left at \(plan.endAge): \(PlanStateCalculator.compactMoney(plan.leftAtEnd))")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(colors: card.gradient, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).ottyEyebrow().padding(.horizontal, 4)
            content()
        }
    }

    /// Fixes the app made for you, in the same shape as a what-if.
    private var suggestions: [Suggestion] {
        guard let plan else { return [] }
        var list: [Suggestion] = []
        if let gap = plan.gap, plan.state == .bridgeableGap {
            list += gap.bridges.filter(\.covers).prefix(2).map {
                Suggestion(title: $0.title, detail: $0.detail, tag: "Covers the gap", good: true)
            }
        }
        list += plan.waysThrough.prefix(3).map {
            Suggestion(title: $0.title, detail: $0.detail, tag: $0.result, good: $0.works)
        }
        return list
    }
}

struct Suggestion: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let tag: String
    let good: Bool
}

/// A what-if the app made for you: dashed like any what-if, marked "Suggested".
private struct SuggestedRow: View {
    let suggestion: Suggestion

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Suggested")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.549, green: 0.353, blue: 0.118))
                Text(suggestion.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text(suggestion.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(suggestion.tag)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(suggestion.good ? OttyTheme.primary : OttyTheme.textSecondary)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90, alignment: .trailing)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OttyTheme.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(OttyTheme.primary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .contentShape(Rectangle())
    }
}

private struct StartTile: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 18))
                .foregroundStyle(OttyTheme.primary)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(OttyTheme.textPrimary)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ottyCard()
        .contentShape(Rectangle())
    }
}
