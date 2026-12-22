import SwiftUI

/// Above this many years of spending to spare, an exact count ("42.5 years")
/// reads as false precision; say "plenty to spare" instead.
let plentyOfSpareYears: Double = 10

// MARK: - Why screen: the depth behind the Home card

/// One tap behind the Home card: how the answer changes with the stop age, the cash gap if there is
/// one, what weaker markets would do, and the balance over time. Home keeps the one answer.
struct PlanWhyView: View {
    @Bindable var viewModel: ProfileViewModel
    var onOpenDetail: () -> Void = {}

    @State private var showingTimingSheet = false

    private var currentYear: Int { Calendar.current.component(.year, from: Date()) }
    private var analysis: HomeAnalysis? { viewModel.homeAnalysis }

    var body: some View {
        ZStack {
            OttyBackgroundView()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // The intro repeats the card's sentence; when there's a problem, its own card says it instead.
                    if let plan = analysis?.planState, plan.state == .comfortable || plan.state == .tight {
                        Text(PlanStateCard(summary: plan, goal: viewModel.profile.goal).subline)
                            .font(.system(size: 16))
                            .foregroundStyle(OttyTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }

                    if let ladder = analysis?.ladder {
                        StopAgeChart(
                            ladder: ladder,
                            endAge: analysis?.planState?.endAge ?? 85
                        ) { age in
                            viewModel.profile.goal.retirementIntent = .atAge
                            viewModel.profile.goal.targetRetirementAge = age
                            viewModel.save()
                        }
                    }

                    if let plan = analysis?.planState {
                        problemCard(plan)
                        weakerMarketsCard(plan)
                    }

                    TrajectoryCard(result: viewModel.result, currentYear: currentYear, profile: viewModel.planProfile, viewModel: viewModel)

                    if viewModel.profile.goal.statedTargetAge == nil {
                        Button { showingTimingSheet = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "target").font(.system(size: 13))
                                Text("Have an age in mind? Set a target").font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundStyle(OttyTheme.primary)
                            .padding(.horizontal, 4)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("More to know").ottyEyebrow().padding(.horizontal, 4).padding(.top, 8)
                    HomeInsightsCarousel(
                        tips: tips,
                        profile: viewModel.profile,
                        assetHistory: viewModel.assetHistory,
                        showPeerComparison: viewModel.showPeerComparison,
                        onEnablePeerComparison: { viewModel.showPeerComparison = true; viewModel.save() },
                        onAddressGap: { viewModel.pendingTabSelection = 2 }
                    )
                }
                .padding()
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showingTimingSheet, onDismiss: { viewModel.save() }) {
            RetirementTimingSheet(viewModel: viewModel) { showingTimingSheet = false }
        }
    }

    private var title: String {
        switch analysis?.planState?.state {
        case .unbridgeableGap: return "Why not on track yet"
        case .notSupported: return "Why it runs out"
        default: return "Why on track"
        }
    }

    /// The spending-pattern tip (not tied to the status) plus the summary tip while there's no plan state.
    private var tips: [PlanTip] {
        var tips: [PlanTip] = []
        if let patternTip = PlanTipsEngine.spendingPatternTip(
            spendingHistory: viewModel.pastMonthlySpending,
            monthlyBudget: viewModel.monthlyBudget
        ) {
            tips.append(patternTip)
        }
        if analysis?.planState == nil, let summaryTip = analysis?.summaryTip {
            tips.append(summaryTip)
        }
        return tips
    }

    // MARK: Cards

    @ViewBuilder
    private func problemCard(_ plan: PlanStateSummary) -> some View {
        switch plan.state {
        case .bridgeableGap, .unbridgeableGap:
            if let gap = plan.gap {
                WhyCard(eyebrow: "The cash gap") {
                    Text(gapText(gap, bridgeable: plan.state == .bridgeableGap))
                    linkButton(plan.state == .bridgeableGap ? "Choose how to cover it" : "See ways through")
                }
            }
        case .notSupported:
            WhyCard(eyebrow: "Where it runs out") {
                Text(runOutText(plan))
                linkButton(plan.waysThrough.isEmpty ? "See what would change it"
                           : plan.waysThrough.count == 1 ? "See a way back" : "See \(plan.waysThrough.count) ways back")
            }
        case .comfortable, .tight:
            EmptyView()
        }
    }

    private func runOutText(_ plan: PlanStateSummary) -> String {
        let age = plan.runOutAge ?? plan.endAge
        let early = max(plan.endAge - age, 0)
        return "Money runs out in \(String(plan.runOutYear ?? plan.currentYear)), at \(age): \(early) year\(early == 1 ? "" : "s") before \(plan.endAge)."
    }

    private func gapText(_ gap: GapAnalysis, bridgeable: Bool) -> String {
        var text = "Short by about \(PlanStateCalculator.compactMoney(gap.totalShort)) in \(PlanStateText.yearSpan(gap))."
        if bridgeable {
            switch gap.bridges.first(where: \.covers)?.kind {
            case .sellHome: text += " Selling your home earlier can cover it."
            case .early401k: text += " Drawing your 401(k) early can cover it."
            case .both: text += " Your home and 401(k) together can cover it."
            case nil: break
            }
        } else {
            text += " Nothing in your plan covers it yet."
        }
        if analysis?.ladder?.earlierGapAge != nil {
            text += " It happens whatever age you stop."
        }
        return text
    }

    @ViewBuilder
    private func weakerMarketsCard(_ plan: PlanStateSummary) -> some View {
        if let holds = plan.holdsInWeakerMarkets, plan.state != .notSupported {
            WhyCard(eyebrow: "If markets do worse") {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: holds ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(holds ? OttyTheme.primary : OttyTheme.warning)
                    Text(holds
                         ? "If investments grow 2 points slower every year, the plan still holds."
                         : plan.weakerMarketsRunOut
                            ? "If investments grow 2 points slower every year, the money would run out before \(plan.endAge)."
                            : "If investments grow 2 points slower every year, you'd be a few years short of cash along the way.")
                }
            }
        }
    }

    private func linkButton(_ title: String) -> some View {
        Button(action: onOpenDetail) {
            HStack(spacing: 4) {
                Text(title)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(OttyTheme.primary)
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
    }
}

/// A plain card with a sentence-case eyebrow.
private struct WhyCard<Content: View>: View {
    let eyebrow: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow).ottyEyebrow()
            content
                .font(.system(size: 15))
                .foregroundStyle(OttyTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}

// MARK: - Stop-age bars

/// How much spending is left to spare at the end, for a handful of stop ages. Tapping one makes it the target.
struct StopAgeChart: View {
    let ladder: RetirementLadder
    let endAge: Int
    let onPick: (Int) -> Void

    private let maxBar: CGFloat = 96

    /// The tallest bar is the largest amount left among the ages that work.
    private var largest: Double {
        max(ladder.rungs.filter { $0.verdict != .fails }.map(\.leftAtEnd).max() ?? 1, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Left at \(endAge), by the age you stop").ottyEyebrow()

            // When every age gives the same result, bars add nothing: one sentence says it.
            if !allAlike {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(ladder.rungs) { rung in
                        Button { onPick(rung.age) } label: { bar(rung) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Stop at \(rung.age): \(topLabel(rung))")
                    }
                }
            }

            Text(caption)
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    /// Every age runs out the same way, or every age leaves (about) the same amount.
    private var allAlike: Bool {
        if ladder.rungs.allSatisfy({ $0.verdict == .fails }) { return true }
        guard ladder.rungs.allSatisfy({ $0.verdict != .fails }) else { return false }
        let amounts = ladder.rungs.map(\.leftAtEnd)
        guard let low = amounts.min(), let high = amounts.max() else { return true }
        return high - low <= max(abs(high) * 0.02, 1_000)
    }

    private var caption: String {
        if allAlike, ladder.rungs.allSatisfy({ $0.verdict != .fails }), let first = ladder.rungs.first {
            return "Every age leaves about \(PlanStateCalculator.compactMoney(first.leftAtEnd)) at \(endAge), so when you stop doesn't change the money."
        }
        if allAlike, ladder.sameAnswerSentence == nil {
            return "Every age gives about the same result."
        }
        return ladder.sameAnswerSentence ?? "Tap an age to make it your target."
    }

    private func bar(_ rung: RetirementLadder.Rung) -> some View {
        let highlighted = rung.isTarget || (rung.isEarliest && !ladder.rungs.contains(where: \.isTarget))
        return VStack(spacing: 4) {
            Text(topLabel(rung))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(rung.verdict == .fails ? OttyTheme.textSecondary : OttyTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            RoundedRectangle(cornerRadius: 6)
                .fill(barColor(rung, highlighted: highlighted))
                .frame(height: barHeight(rung))
            Text(rung.age <= ladder.currentAge ? "Now" : String(rung.age))
                .font(.system(size: 14, weight: highlighted ? .bold : .medium))
                .foregroundStyle(highlighted ? OttyTheme.textPrimary : OttyTheme.textSecondary)
            Text(rung.isTarget ? "Target" : rung.isEarliest ? "Earliest" : " ")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OttyTheme.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func topLabel(_ rung: RetirementLadder.Rung) -> String {
        switch rung.verdict {
        case .works, .thin: return PlanStateCalculator.compactMoney(max(rung.leftAtEnd, 0))
        case .fails:
            if let out = rung.runOutAge { return "Out at \(out)" }
            return "Short"
        }
    }

    private func barHeight(_ rung: RetirementLadder.Rung) -> CGFloat {
        guard rung.verdict != .fails else { return 6 }
        let share = min(max(rung.leftAtEnd, 0) / largest, 1)
        return 12 + CGFloat(share) * (maxBar - 12)
    }

    private func barColor(_ rung: RetirementLadder.Rung, highlighted: Bool) -> Color {
        switch rung.verdict {
        case .fails: return OttyTheme.textSecondary.opacity(0.25)
        case .thin: return OttyTheme.warning
        case .works: return highlighted ? OttyTheme.primary : OttyTheme.primary.opacity(0.45)
        }
    }
}

extension RetirementLadder {
    /// One sentence for the whole ladder when every age gives the same answer.
    var sameAnswerSentence: String? {
        guard rungs.count > 1, let first = rungs.first else { return nil }
        if rungs.allSatisfy({ $0.verdict == .works && ($0.cushionYears ?? 0) > plentyOfSpareYears }) {
            return "Every age from \(first.age <= currentAge ? "today" : String(first.age)) works, with plenty to spare. Tap an age to make it your target."
        }
        if rungs.allSatisfy({ $0.verdict == .fails && $0.runOutAge != nil && $0.runOutAge == first.runOutAge }),
           let age = first.runOutAge {
            return "Whatever age you stop, the money runs out around \(age). Stopping later doesn't change that, so the fix is elsewhere."
        }
        return nil
    }
}
