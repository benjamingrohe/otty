import SwiftUI

/// The dedicated "what's happening, and what to do about it" experience —
/// the top-most section of Insights whenever the plan isn't green, taking
/// priority over Life Scenarios and everything else on the screen. Split
/// into two parts: a structured, plain-facts "Gap" card (no recommendations
/// mixed in), then each concrete fix as its own card with a color-coded
/// outcome badge, a small before/after mini-chart using the real test
/// projection each tip's own calculation already ran, and — where a
/// scenario can already represent the fix — a "Try this as a scenario"
/// link using the exact values that calculation found.
struct AddressTheGapSection: View {
    @Bindable var viewModel: ProfileViewModel
    let summaryTip: PlanTip?
    let gapDetails: PlanGapDetails?
    let detailedTips: [PlanTip]

    @State private var scenarioWizardContext: ScenarioEditorContext? = nil

    var body: some View {
        if let summaryTip {
            VStack(alignment: .leading, spacing: 16) {
                gapCard(summaryTip)

                VStack(alignment: .leading, spacing: 10) {
                    Text("What you can do").ottyEyebrow()
                        .padding(.horizontal, 4)

                    if detailedTips.isEmpty {
                        Text(emptyStateMessage)
                            .font(.system(size: 13))
                            .foregroundStyle(OttyTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    } else {
                        ForEach(detailedTips) { tip in
                            optionCard(tip)
                        }
                    }
                }
            }
            .sheet(item: $scenarioWizardContext) { context in
                ScenarioWizardView(viewModel: viewModel, context: context) { _ in
                    scenarioWizardContext = nil
                }
            }
        }
    }

    private var emptyStateMessage: String {
        guard let gapDetails else {
            return "No specific lever — like selling an asset sooner or early retirement account access — meaningfully changes this on its own."
        }
        if gapDetails.status == .red {
            return "No specific lever — like selling an asset sooner, early retirement account access, or extra income — fully resolves this on its own. Your plan is still projected to run out by \(gapDetails.startYear)."
        } else {
            return "No specific lever — like selling an asset sooner or early retirement account access — meaningfully changes this on its own. Your plan already recovers on its own by \(gapDetails.endYear)."
        }
    }

    // MARK: - Section 1: the plain facts

    @ViewBuilder
    private func gapCard(_ summaryTip: PlanTip) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: summaryTip.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text(summaryTip.title)
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
            }

            if let gapDetails {
                HStack(spacing: 28) {
                    statPair(
                        label: gapDetails.status == .red ? "Runs out in" : "Gap starts",
                        value: String(gapDetails.startYear),
                        valueColor: OttyTheme.textPrimary
                    )
                    statPair(
                        label: "Total shortfall (\(gapDetails.startYear)–\(gapDetails.endYear))",
                        value: gapDetails.totalShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))),
                        valueColor: OttyTheme.numberAccent
                    )
                }
                Divider()
                HStack(spacing: 28) {
                    statPair(
                        label: gapDetails.status == .red ? "Plan ends" : "Recovers by",
                        value: String(gapDetails.endYear),
                        valueColor: OttyTheme.textPrimary,
                        large: false
                    )
                    statPair(
                        label: "Balance then",
                        value: gapDetails.balanceAtEnd.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))),
                        valueColor: gapDetails.status == .red ? OttyTheme.warning : OttyTheme.primary,
                        large: false
                    )
                }
            } else {
                // Falls back to the prose message if structured gap details
                // aren't available for some reason (e.g. a status this
                // section doesn't fully support yet) — never shows a blank
                // card.
                Text(summaryTip.message)
                    .font(.system(size: 14))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    @ViewBuilder
    private func statPair(label: String, value: String, valueColor: Color, large: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OttyTheme.textSecondary)
            Text(value)
                .font(.system(size: large ? 22 : 18, weight: .bold, design: .serif))
                .foregroundStyle(valueColor)
        }
    }

    // MARK: - Section 2: options

    @ViewBuilder
    private func optionCard(_ tip: PlanTip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: tip.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text(tip.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
            }

            if let outcome = tip.outcome {
                outcomeBadge(outcome)
            }

            if let tradeOff = tip.withdrawalTradeOff {
                tradeOffStats(tradeOff)
            }

            if let saleTradeOff = tip.saleTradeOff {
                saleTradeOffStats(saleTradeOff)
            }

            if let spendingTradeOff = tip.spendingTradeOff {
                spendingTradeOffStats(spendingTradeOff)
            }

            if let idleCashInfo = tip.idleCashInfo {
                idleCashStats(idleCashInfo)
            }

            Text(tip.message)
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let comparison = tip.impactComparison, tip.withdrawalTradeOff == nil, tip.saleTradeOff == nil, tip.spendingTradeOff == nil, tip.idleCashInfo == nil {
                MiniImpactChart(comparison: comparison)
            }

            if let suggestedScenario = tip.suggestedScenario {
                Button {
                    scenarioWizardContext = .prefilled(suggestedScenario)
                } label: {
                    HStack(spacing: 4) {
                        Text("Try this as a scenario")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(OttyTheme.primary)
                .padding(.top, 2)
            }

            #if DEBUG
            if tip.idleCashInfo != nil, let comparison = tip.impactComparison {
                NavigationLink {
                    DebugProjectionView(viewModel: viewModel, overrideYearByYear: comparison.testYearByYear, overrideTitle: "Idle Cash — \(tip.idleCashInfo?.destinationLabel ?? "") Sweep Test")
                } label: {
                    Text("Debug: inspect \((tip.idleCashInfo?.destinationLabel ?? "").lowercased()) sweep (year-by-year)")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(OttyTheme.textSecondary)
                .padding(.top, 2)
            }
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    @ViewBuilder
    private func idleCashStats(_ info: PlanTipIdleCashInfo) -> some View {
        if info.gapFullyResolved {
            badge(text: "✓ Fully resolves the shortfall", color: OttyTheme.primary)
        } else if info.shortfallReduction > 1 {
            let formattedReduction = info.shortfallReduction.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedRemaining = info.remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            badge(text: "Reduces shortfall by \(formattedReduction) — still short \(formattedRemaining)", color: OttyTheme.numberAccent)
        } else if info.planEndBalanceIncrease > 1 {
            let formattedIncrease = info.planEndBalanceIncrease.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            badge(text: "Still worth \(formattedIncrease) extra toward your plan", color: OttyTheme.numberAccent)
        } else {
            badge(text: "Doesn't meaningfully change the outcome", color: OttyTheme.textSecondary)
        }
    }

    @ViewBuilder
    private func spendingTradeOffStats(_ tradeOff: PlanTipSpendingTradeOff) -> some View {
        if tradeOff.gapFullyResolved {
            badge(text: "✓ Fully resolves the shortfall", color: OttyTheme.primary)
        } else {
            let formattedRemaining = tradeOff.remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            badge(text: "Still short \(formattedRemaining)", color: OttyTheme.numberAccent)
        }
    }

    @ViewBuilder
    private func saleTradeOffStats(_ tradeOff: PlanTipSaleTradeOff) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if tradeOff.gapFullyResolved {
                badge(text: "✓ Fully resolves the shortfall", color: OttyTheme.primary)
            } else {
                let formattedRemaining = tradeOff.remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
                badge(text: "Helps, but still short \(formattedRemaining)", color: OttyTheme.numberAccent)
            }
            // Only show the before → after balance when it actually moves; when
            // both end at the same floor ("$20,000 → $20,000") it says nothing.
            if abs(tradeOff.newOverallEndingBalance - tradeOff.originalOverallEndingBalance) >= 1 {
            HStack(spacing: 6) {
                Text(tradeOff.originalOverallEndingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .strikethrough()
                Image(systemName: "arrow.right")
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.textSecondary)
                Text(tradeOff.newOverallEndingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("by \(String(tradeOff.planEndYear))")
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            }
            if tradeOff.newStatus != tradeOff.originalStatus {
                Text("⚠️ Also changes your plan's overall status")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OttyTheme.warning)
            }
        }
    }

    @ViewBuilder
    private func tradeOffStats(_ tradeOff: PlanTipWithdrawalTradeOff) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 24) {
                statPair(
                    label: "Withdrawn",
                    value: tradeOff.totalWithdrawn.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))),
                    valueColor: OttyTheme.textPrimary,
                    large: false
                )
                statPair(
                    label: "Penalty + tax",
                    value: tradeOff.penaltyAndTaxCost.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))),
                    valueColor: OttyTheme.warning,
                    large: false
                )
            }
            // Only show the before → after balance when it actually moves; when
            // both end at the same floor ("$20,000 → $20,000") it says nothing.
            if abs(tradeOff.newOverallEndingBalance - tradeOff.originalOverallEndingBalance) >= 1 {
            HStack(spacing: 6) {
                Text(tradeOff.originalOverallEndingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .strikethrough()
                Image(systemName: "arrow.right")
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.textSecondary)
                Text(tradeOff.newOverallEndingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("by \(String(tradeOff.planEndYear))")
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            }
            if tradeOff.newStatus != tradeOff.originalStatus {
                Text("⚠️ Also changes your plan's overall status")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OttyTheme.warning)
            }
        }
    }

    @ViewBuilder
    private func outcomeBadge(_ outcome: PlanTipOutcome) -> some View {
        switch outcome {
        case .fullyResolves(let byYear):
            badge(text: "✓ Fully resolves by \(String(byYear))", color: OttyTheme.primary)
        case .extraYears(let years, let newRunOutYear):
            badge(text: "Buys \(years) more year\(years == 1 ? "" : "s") — until \(String(newRunOutYear))", color: OttyTheme.numberAccent)
        case .partialReduction(let amount, let remainingGap):
            let formattedAmount = amount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedRemaining = remainingGap.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            badge(text: "Reduces shortfall by \(formattedAmount) — still short \(formattedRemaining)", color: OttyTheme.numberAccent)
        }
    }

    private func badge(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }
}

/// A small, label-free "before vs. after" line chart — deliberately minimal
/// (no axes, no legend) since it's a quick visual gut-check inside an
/// option card, not a detailed chart in its own right. Uses the real test
/// projection each tip's calculation already ran, not a separately re-run
/// one.
private struct MiniImpactChart: View {
    let comparison: PlanTipImpactComparison

    var body: some View {
        GeometryReader { geo in
            let allBalances = comparison.baseYearByYear.map(\.endingBalance) + comparison.testYearByYear.map(\.endingBalance)
            let minY = allBalances.min() ?? 0
            let maxY = allBalances.max() ?? 1
            let yRange = max(maxY - minY, 1)

            let allIndices = (comparison.baseYearByYear.map(\.yearIndex) + comparison.testYearByYear.map(\.yearIndex))
            let minX = Double(allIndices.min() ?? 0)
            let maxX = Double(allIndices.max() ?? 1)
            let xRange = max(maxX - minX, 1)

            ZStack {
                line(for: comparison.baseYearByYear, in: geo.size, minX: minX, xRange: xRange, minY: minY, yRange: yRange)
                    .stroke(Color.black.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 3]))
                line(for: comparison.testYearByYear, in: geo.size, minX: minX, xRange: xRange, minY: minY, yRange: yRange)
                    .stroke(OttyTheme.numberAccent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
    }

    /// Maps each year's (yearIndex, endingBalance) directly to pixel
    /// coordinates within the given size — explicit and predictable,
    /// rather than depending on a charting framework's own auto-sizing,
    /// which is what produced the collapsed-width bug in the first place.
    private func line(for years: [YearProjection], in size: CGSize, minX: Double, xRange: Double, minY: Double, yRange: Double) -> Path {
        var path = Path()
        for (index, year) in years.enumerated() {
            let xFraction = (Double(year.yearIndex) - minX) / xRange
            let yFraction = (year.endingBalance - minY) / yRange
            let point = CGPoint(
                x: size.width * CGFloat(xFraction),
                y: size.height * (1 - CGFloat(yFraction))
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}
