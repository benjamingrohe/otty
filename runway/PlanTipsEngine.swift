import Foundation

/// Pure, structured facts about the current gap for the new "The Gap"
/// section — see PlanTipsEngine.gapDetails().
/// Pure, structured facts about the current situation — works for both a
/// temporary gap (warning) and a permanent shortfall (red), since the UI
/// needs to show meaningfully different labels for each ("recovers by" vs.
/// "plan ends", "gap starts" vs. "runs out") even though the underlying
/// shape (a start point, a magnitude, an end point, a balance then) is the
/// same. `status` lets the UI pick the right wording without duplicating
/// this struct.
nonisolated struct PlanGapDetails {
    let status: RunwayStatus
    let startYear: Int          // gap starts (warning) / runs out (red)
    let totalShortfall: Double  // cumulative shortfall through endYear
    let endYear: Int            // recovery year (warning) / plan's final year (red)
    let balanceAtEnd: Double    // balance at endYear
}

/// What actively sweeping excess checking cash into ONE higher-yield
/// destination (rather than letting it sit at 0%) does to the gap —
/// simulated dynamically year by year via ProjectionEngine's sweep
/// parameter. Savings and stocks are now separate tips/cards each using
/// this same struct, rather than one card conflating both destinations.
nonisolated struct PlanTipIdleCashInfo {
    let checkingBalance: Double
    let bufferAmount: Double
    let excessAmount: Double
    let destinationLabel: String
    let growthRate: Double
    let gapFullyResolved: Bool
    let shortfallReduction: Double
    let remainingShortfall: Double
    /// The plan's final-year balance increase — a fixed comparison point
    /// (unlike the gap's recovery index, which can shift between base and
    /// test), so this stays reliable even when the shortfall reduction
    /// itself is negligible. Still a real, positive outcome worth showing
    /// on its own, not just when it happens to close the gap.
    let planEndBalanceIncrease: Double
}

/// The structured version of what a tip's message currently only describes
/// in prose — which of the three outcomes evaluateImpact found. Drives a
/// color-coded badge instead of the UI re-parsing it back out of text.
nonisolated enum PlanTipOutcome {
    case fullyResolves(byYear: Int)
    case extraYears(Int, newRunOutYear: Int)     // red-status only — a temporary gap has no "runs out" to measure against
    case partialReduction(amount: Double, remainingGap: Double)
}

/// The comparison data for a small inline "before vs. after" chart — using
/// the real test projection each tip's own calculation already ran, not a
/// separately re-run one.
nonisolated struct PlanTipImpactComparison {
    let baseYearByYear: [YearProjection]
    let testYearByYear: [YearProjection]
    let currentYear: Int
}

/// The concrete cost of using an early 401(k)/retirement-account withdrawal
/// to bridge a gap — shown regardless of whether it's strictly necessary to
/// close the gap, since the point is letting the person see and weigh the
/// real trade-off, not have the tip engine silently decide it's not worth
/// mentioning just because the gap would resolve on its own anyway.
nonisolated struct PlanTipWithdrawalTradeOff {
    let totalWithdrawn: Double
    let penaltyAndTaxCost: Double
    let assetBalanceAtPlanEndWithWithdrawal: Double
    let assetBalanceAtPlanEndWithoutWithdrawal: Double
    let overallEndingBalanceReduction: Double
    /// The plan's actual ending balance in both cases — an absolute figure
    /// reads more concretely than the delta alone ("$X → $Y" rather than
    /// just "$Z lower").
    let originalOverallEndingBalance: Double
    let newOverallEndingBalance: Double
    /// Whether the withdrawal changes the plan's overall status (e.g. tips
    /// it from on-track into at-risk) — often more meaningful than the raw
    /// dollar delta, since it's the signal that actually changes what
    /// someone should do about it.
    let originalStatus: RunwayStatus
    let newStatus: RunwayStatus
    let planEndYear: Int
}

/// The concrete effect of selling a real estate asset earlier than
/// currently planned — shown regardless of whether it fully closes the
/// gap, same principle as the withdrawal trade-off above. Deliberately
/// sticks to values read directly off the two full projections (does the
/// shortfall actually disappear, and what happens to the plan's overall
/// balance/status) rather than trying to isolate "sale proceeds" as its own
/// figure, since how the engine books a sale's cash internally wasn't
/// something to guess at.
nonisolated struct PlanTipSaleTradeOff {
    let saleYear: Int
    let gapFullyResolved: Bool
    let remainingShortfall: Double
    let originalOverallEndingBalance: Double
    let newOverallEndingBalance: Double
    let originalStatus: RunwayStatus
    let newStatus: RunwayStatus
    let planEndYear: Int
}

/// The concrete effect of a spending change (variable or fixed) intended
/// to close a gap — deliberately does NOT include a projected
/// ending-balance figure. Unlike the sale/withdrawal trade-offs, a spending
/// cut here is modeled as a PERMANENT change starting now, not something
/// confined to the gap window — so projecting decades forward assumes the
/// person keeps spending at that reduced level forever, which produces
/// wildly unrealistic long-run numbers (a multi-million-dollar balance
/// built on the assumption of near-zero spending for 30+ years). Only the
/// gap-closing outcome itself is shown.
nonisolated struct PlanTipSpendingTradeOff {
    let monthlyCutAmount: Double
    let gapFullyResolved: Bool
    let remainingShortfall: Double
}

nonisolated struct PlanTip: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let message: String
    /// When set, this tip has a concrete, actionable fix — pre-filled as a
    /// real LifeScenario using the exact values the tip's own calculation
    /// already found, so "try this" opens the scenario wizard ready to go
    /// rather than asking the person to re-enter numbers they were just
    /// told.
    var suggestedScenario: LifeScenario? = nil
    /// True only for the single, short Home-teaser tip (summaryTip's
    /// output) — shows a "See what to do" link into the dedicated Insights
    /// section. False for every detailed option tip and for the unrelated
    /// spending-pattern tip, neither of which belongs on Home anymore.
    var showsAddressGapButton: Bool = false
    var outcome: PlanTipOutcome? = nil
    var impactComparison: PlanTipImpactComparison? = nil
    var withdrawalTradeOff: PlanTipWithdrawalTradeOff? = nil
    var saleTradeOff: PlanTipSaleTradeOff? = nil
    var spendingTradeOff: PlanTipSpendingTradeOff? = nil
    var idleCashInfo: PlanTipIdleCashInfo? = nil
}

/// Generates situational, actionable tips when a plan isn't fully green.
/// Split into two tiers: summaryTip is the single, short explanation shown
/// on Home (just enough to know something needs attention), and
/// detailedTips is the full set of specific, actionable fixes — shown only
/// in the dedicated "Address the Gap" Insights section, not on Home.
nonisolated enum PlanTipsEngine {
    /// Pure, structured facts about the current gap — start year, TOTAL
    /// shortfall across the whole recovery window (summed via
    /// windowedShortfall, not just the single worst year), recovery year,
    /// and the balance at that point. Deliberately kept separate from
    /// temporaryGapTip's own message, which still folds in its own
    /// real-estate/401(k) search for Home's teaser text — this is pure
    /// explanation with no recommendations, for the new "The Gap" section.
    /// Pure, structured facts for the "The Gap" section — for a warning
    /// (temporary gap), the window runs from the first shortfall to when
    /// it recovers; for red (permanent shortfall), it runs from the
    /// run-out point through the plan's final year, since there's no
    /// recovery to bound the window instead.
    static func gapDetails(result: ProjectionResult, currentYear: Int) -> PlanGapDetails? {
        if result.status == .warning {
            guard let firstShortfall = result.firstShortfallYear else { return nil }
            let resolveIndex = recoveryYearIndex(result, after: firstShortfall)
            let total = windowedShortfall(result, through: resolveIndex)
            let balance = result.yearByYear.first(where: { $0.yearIndex == resolveIndex })?.endingBalance ?? 0
            return PlanGapDetails(
                status: .warning,
                startYear: currentYear + firstShortfall,
                totalShortfall: total,
                endYear: currentYear + resolveIndex,
                balanceAtEnd: balance
            )
        } else if result.status == .red, let runOutIndex = result.yearsUntilMoneyRunsOut {
            let planEndIndex = result.yearByYear.last?.yearIndex ?? runOutIndex
            let total = totalUnmetShortfall(result)
            return PlanGapDetails(
                status: .red,
                startYear: currentYear + runOutIndex,
                totalShortfall: total,
                endYear: currentYear + planEndIndex,
                // A permanently-underwater plan's TRUE final balance is
                // negative, but the engine's liquidity floors (checking
                // and savings each protected at a minimum, by default
                // $20K) keep endingBalance from ever reflecting that — it
                // floors at roughly that protected minimum instead of
                // going negative. Showing that floored figure here would
                // read as false reassurance ("you still have $20K"), and
                // showing the true, unbounded negative (e.g. -$4M) would
                // be its own kind of confusing for a simple stat. 0 is the
                // honest middle ground: money's gone, without a number
                // that doesn't mean anything concrete.
                balanceAtEnd: 0
            )
        }
        return nil
    }

    /// The one tip Home shows when the plan isn't green — explains WHAT's
    /// happening (the gap, or the overall shortfall) without any of the
    /// specific fixes, which now live only in detailedTips.
    static func summaryTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        guard result.status != .green else { return nil }
        var tip: PlanTip?
        if result.status == .red {
            tip = incomeGapTip(profile: profile, result: result, currentYear: currentYear)
        } else {
            tip = temporaryGapTip(profile: profile, result: result, currentYear: currentYear)
        }
        tip?.showsAddressGapButton = true
        return tip
    }

    /// The full set of specific, actionable fixes — real estate sale
    /// timing, early 401(k) access, spending adjustments, and their
    /// combinations. Shown only in the "Address the Gap" Insights section.
    static func detailedTips(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> [PlanTip] {
        guard result.status != .green else { return [] }

        var tips: [PlanTip] = []

        // Ordered roughly from most realistic/lowest-friction to farthest
        // out: idle cash (no downside, purely a matter of moving money) →
        // spending cut (common, but a real lifestyle trade-off) → extra
        // income (achievable in principle, but the hardest to actually
        // secure) → selling sooner / early retirement-account access
        // (bigger, more consequential single decisions) → the combined fix
        // (only surfaces when neither lever alone is enough).
        if let tip = idleCashSavingsTip(profile: profile, result: result, currentYear: currentYear) {
            tips.append(tip)
        }

        if let tip = idleCashStocksTip(profile: profile, result: result, currentYear: currentYear) {
            tips.append(tip)
        }

        if let tip = spendingCutTip(profile: profile, result: result, currentYear: currentYear) {
            tips.append(tip)
        }

        if let tip = additionalIncomeTip(profile: profile, result: result, currentYear: currentYear) {
            tips.append(tip)
        }

        // Both of these evaluate for warning AND red — a temporary gap can
        // still meaningfully benefit from selling sooner or early 401(k)
        // access, not just a permanent failure. Each reports full
        // resolution, partial improvement, or (for red) extra years bought
        // — whichever applies.
        tips.append(contentsOf: earlierSaleTips(profile: profile, result: result, currentYear: currentYear))
        tips.append(contentsOf: earlyWithdrawalTips(profile: profile, result: result, currentYear: currentYear))

        if let tip = combinedFixTip(profile: profile, result: result, currentYear: currentYear) {
            tips.append(tip)
        }

        return tips
    }

    // MARK: - Shared measurement helpers

    /// Extra yearly income above this isn't a realistic "part-time work or
    /// consulting" suggestion, so that tip is hidden.
    static let realisticExtraIncomeCap: Double = 60_000

    /// A spending cut must leave at least this share of today's flexible
    /// spending to count as a realistic suggestion.
    static let minimumSpendingShareAfterCut: Double = 0.4

    private static func totalUnmetShortfall(_ result: ProjectionResult) -> Double {
        result.yearByYear.reduce(0.0) { $0 + $1.unmetShortfall }
    }

    /// Shortfall summed ONLY through a given year index — used to judge a
    /// what-if by its effect on a SPECIFIC gap window, rather than the whole
    /// 45-year plan. This matters: optimizing for the whole plan can actually
    /// prefer NOT selling an underwater property early (since holding it lets
    /// it keep appreciating), which is technically optimal long-term but
    /// useless for answering "how do I bridge THIS gap."
    private static func windowedShortfall(_ result: ProjectionResult, through windowEnd: Int) -> Double {
        result.yearByYear
            .filter { $0.yearIndex <= windowEnd }
            .reduce(0.0) { $0 + $1.unmetShortfall }
    }

    /// The year a temporary gap recovers — the year after the LAST year with a
    /// real shortfall from startIndex onward.
    private static func recoveryYearIndex(_ result: ProjectionResult, after startIndex: Int) -> Int {
        let lastShortfallIndex = result.yearByYear
            .filter { $0.yearIndex >= startIndex && ($0.unmetShortfall > 1 || $0.outstandingShortfall > 1) }
            .map { $0.yearIndex }
            .max()
        return (lastShortfallIndex ?? startIndex) + 1
    }

    private struct WhatIfImpact {
        let fullyResolves: Bool
        let extraYears: Int?       // only set when there's a permanent run-out to compare against
        let shortfallReduction: Double // dollar amount the total shortfall dropped by (0 if none)
    }

    /// Matches PremiumStatusCard's own status labels exactly, so a status
    /// mentioned here and on the status card never disagree in wording.
    private static func statusLabel(_ status: RunwayStatus) -> String {
        switch status {
        case .green: return "On Track"
        case .yellow: return "At Risk"
        case .warning: return "Temporary Gap"
        case .red: return "Off Track"
        }
    }

    private static func evaluateImpact(original: ProjectionResult, test: ProjectionResult) -> WhatIfImpact {
        let fullyResolves = test.status == .green || test.firstShortfallYear == nil
        var extraYears: Int? = nil
        if let originalRunOut = original.yearsUntilMoneyRunsOut, let newRunOut = test.yearsUntilMoneyRunsOut, newRunOut > originalRunOut {
            extraYears = newRunOut - originalRunOut
        }
        let reduction = totalUnmetShortfall(original) - totalUnmetShortfall(test)
        return WhatIfImpact(fullyResolves: fullyResolves, extraYears: extraYears, shortfallReduction: max(reduction, 0))
    }

    /// The range of calendar years that STILL have a meaningful shortfall in the
    /// given result, searching from fromIndex onward — used to find exactly
    /// where a partial fix's coverage runs out.
    private static func remainingShortfallWindow(_ result: ProjectionResult, from fromIndex: Int, currentYear: Int) -> (start: Int, end: Int)? {
        let shortfallYears = result.yearByYear
            .filter { $0.yearIndex >= fromIndex && $0.unmetShortfall > 1 }
            .map { $0.yearIndex }
        guard let first = shortfallYears.min(), let last = shortfallYears.max() else { return nil }
        return (currentYear + first, currentYear + last + 1)
    }

    // MARK: - Scenario: temporary gap before recovery (warning only)

    /// Builds a concrete, sequential plan. Two important corrections baked in:
    ///
    /// 1. Candidate sale years are constrained to ones where the property
    ///    actually has positive equity, read DIRECTLY from the baseline
    ///    projection (which tracks equity even pre-sale) — this avoids ever
    ///    recommending a sale year where the property is still underwater on
    ///    its mortgage and would net effectively nothing.
    /// 2. The message explicitly acknowledges that a sale can NEVER help
    ///    retroactively — if the best sale year is after the shortfall
    ///    starts, there's an unavoidable uncovered gap before it, stated
    ///    plainly, rather than a confusing "covers until [a year before the
    ///    sale even happens]" claim.
    /// If a short (<=1 year) gap is caused SOLELY by the liquidity floor on
    /// savings/checking — verified by re-running the projection with both
    /// floors at $0 and confirming the shortfall genuinely disappears —
    /// returns the "safety net" framing instead of generic shortfall
    /// wording. This is a meaningfully different, much less alarming
    /// situation than a real insufficiency: the money technically exists,
    /// it's just walled off by the safety-net setting. Returns nil if the
    /// gap persists even with no floor at all (a genuine shortfall, not a
    /// safety-net issue), so the caller falls back to generic wording.
    private static func floorSafetyNetOpening(profile: FinancialProfile, result: ProjectionResult, firstShortfall: Int, shortfallCalendarYear: Int) -> String? {
        let hasSavings = profile.assets.contains { $0.category == .savings }
        let hasChecking = profile.assets.contains { $0.category == .checking }
        guard hasSavings || hasChecking else { return nil }

        let combinedFloor = (hasSavings ? profile.liquiditySettings.savingsFloor : 0)
            + (hasChecking ? profile.liquiditySettings.checkingFloor : 0)
        guard combinedFloor > 0 else { return nil }

        var zeroFloorProfile = profile
        zeroFloorProfile.liquiditySettings.savingsFloor = 0
        zeroFloorProfile.liquiditySettings.checkingFloor = 0
        let zeroFloorResult = ProjectionEngine.project(profile: zeroFloorProfile)
        let stillShort = zeroFloorResult.yearByYear.first { $0.yearIndex == firstShortfall }?.unmetShortfall ?? 0
        guard stillShort <= 1 else { return nil }

        // Notional, not literal: the real engine never actually lets the
        // balance drop below the floor (unmetShortfall absorbs the rest) —
        // this shows how far past the floor the true need would have gone
        // if the floor didn't exist, which is a far more honest severity
        // signal than a flat balance that never moves.
        let unmetThisYear = result.yearByYear.first { $0.yearIndex == firstShortfall }?.unmetShortfall ?? 0
        let drawsDownTo = max(combinedFloor - unmetThisYear, 0)

        let accountLabel: String
        if hasSavings && hasChecking {
            accountLabel = "savings and checking safety net"
        } else if hasSavings {
            accountLabel = "savings account safety net"
        } else {
            accountLabel = "checking account safety net"
        }

        let formattedFloor = combinedFloor.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        let formattedDrawsDownTo = drawsDownTo.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))

        return "You're on track to reach your goal, but there is a gap to plan for: you're projected to go into your \(accountLabel) of \(formattedFloor), drawing it down to \(formattedDrawsDownTo) to cover your expenses starting around \(shortfallCalendarYear)."
    }

    private static func temporaryGapTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        guard result.status == .warning, let firstShortfall = result.firstShortfallYear else { return nil }

        let shortfallCalendarYear = currentYear + firstShortfall
        let resolveIndex = recoveryYearIndex(result, after: firstShortfall)
        let resolveCalendarYear = currentYear + resolveIndex
        // The TOTAL shortfall across the whole gap window, not just the
        // single worst year — matches the figure shown on the status card
        // and the Insights gap card, so all three never disagree.
        let totalShortfall = windowedShortfall(result, through: resolveIndex)
        let formattedTotal = totalShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))

        // A gap that recovers within a year reads as far less alarming than
        // one that drags on — "serious" is reserved for genuinely
        // multi-year gaps now, not any temporary dip.
        let isShortGap = resolveIndex - firstShortfall <= 1

        var message: String
        if isShortGap, let floorOpening = floorSafetyNetOpening(profile: profile, result: result, firstShortfall: firstShortfall, shortfallCalendarYear: shortfallCalendarYear) {
            message = floorOpening
        } else if isShortGap {
            message = "You're on track to reach your goal, but there's a gap to plan for: you're projected to be short by about \(formattedTotal) starting around \(shortfallCalendarYear)."
        } else {
            message = "You're on track to reach your goal, but there's a serious gap to plan for: you're projected to be short by about \(formattedTotal) starting around \(shortfallCalendarYear)."
        }

        let originalWindowedShortfall = totalShortfall

        var bestAsset: Asset?
        var bestSaleYear: Int?
        var bestResult: ProjectionResult?
        var bestWindowedShortfall = originalWindowedShortfall

        for asset in profile.assets where asset.category == .realEstate {
            let upperBound: Int
            if let planned = asset.plannedSaleYear {
                guard planned > shortfallCalendarYear else { continue }
                upperBound = min(planned, currentYear + resolveIndex)
            } else {
                upperBound = currentYear + resolveIndex
            }
            guard upperBound > shortfallCalendarYear else { continue }

            // Read this asset's equity trajectory directly from the baseline
            // projection (tracked even while locked/pre-sale) to find the
            // first year it's genuinely worth testing — skips years that are
            // provably underwater rather than wasting search effort on them
            // and risking a nonsensical "sell for ~$0" recommendation.
            let firstViableYearIndex = result.yearByYear
                .filter { $0.yearIndex >= firstShortfall }
                .compactMap { year -> Int? in
                    guard let snapshot = year.assetSnapshots.first(where: { $0.assetID == asset.id }) else { return nil }
                    return snapshot.equity > 1 ? year.yearIndex : nil
                }
                .min()

            let lowerBound = max(shortfallCalendarYear, currentYear + (firstViableYearIndex ?? firstShortfall))
            guard lowerBound <= upperBound else { continue }

            for candidateYear in stride(from: lowerBound, through: upperBound, by: 1) {
                var testProfile = profile
                guard let idx = testProfile.assets.firstIndex(where: { $0.id == asset.id }) else { continue }
                testProfile.assets[idx].plannedSaleYear = candidateYear
                let testResult = ProjectionEngine.project(profile: testProfile)
                let testWindowedShortfall = windowedShortfall(testResult, through: resolveIndex)
                if testWindowedShortfall < bestWindowedShortfall {
                    bestAsset = asset
                    bestSaleYear = candidateYear
                    bestResult = testResult
                    bestWindowedShortfall = testWindowedShortfall
                }
            }
        }

        if let realEstateAsset = bestAsset, let saleYear = bestSaleYear, let realEstateResult = bestResult {
            // A sale can never help retroactively — if it happens after the
            // shortfall starts, that lead-in gap is unavoidable regardless of
            // what happens afterward, and needs to be stated plainly rather
            // than folded confusingly into a "covers until" claim.
            let leadGapText = saleYear > shortfallCalendarYear
                ? "You'd have an uncovered gap from \(shortfallCalendarYear) to \(saleYear) regardless of this fix — "
                : ""
            let saleYearIndex = saleYear - currentYear

            if bestWindowedShortfall <= 1 {
                message += " \(leadGapText)Selling \(realEstateAsset.name) in \(saleYear) could cover the rest of the gap through \(resolveCalendarYear)."
            } else if let remaining = remainingShortfallWindow(realEstateResult, from: saleYearIndex, currentYear: currentYear) {
                message += " \(leadGapText)Selling \(realEstateAsset.name) in \(saleYear) could cover the gap from then until \(remaining.start)."

                if let retirementAsset = profile.assets.first(where: { $0.category == .retirement401k }) {
                    var combinedProfile = profile
                    if let idx = combinedProfile.assets.firstIndex(where: { $0.id == realEstateAsset.id }) {
                        combinedProfile.assets[idx].plannedSaleYear = saleYear
                    }
                    let combinedResult = ProjectionEngine.project(profile: combinedProfile, earlyAccess401kAssetID: retirementAsset.id)
                    let combinedWindowedShortfall = windowedShortfall(combinedResult, through: resolveIndex)

                    if combinedWindowedShortfall <= 1 {
                        let owner = retirementAsset.ownerID.flatMap { id in
                            profile.household.people.first(where: { $0.id == id })
                        } ?? profile.household.people.first

                        var yearsEarlyText = ""
                        if let owner {
                            let ageAtNeedYear = owner.currentAge + (remaining.start - currentYear)
                            let yearsEarly = max(60 - ageAtNeedYear, 0)
                            if yearsEarly > 0 {
                                yearsEarlyText = " — about \(yearsEarly) year\(yearsEarly == 1 ? "" : "s") before it normally unlocks at 60"
                            }
                        }
                        message += " After that, you'd need early access to \(retirementAsset.name) starting around \(remaining.start)\(yearsEarlyText) (roughly a 10% penalty) to fully close the gap through \(resolveCalendarYear)."
                    } else {
                        message += " Even with early \(retirementAsset.name) access after that, some gap would likely remain — worth exploring a spending adjustment too."
                    }
                } else {
                    message += " Consider a cash buffer for the remaining window."
                }
            } else {
                message += " \(leadGapText)Selling \(realEstateAsset.name) in \(saleYear) could help meaningfully from then on, though a residual gap may remain."
            }
        } else if let retirementAsset = profile.assets.first(where: { $0.category == .retirement401k }) {
            let testResult = ProjectionEngine.project(profile: profile, earlyAccess401kAssetID: retirementAsset.id)
            let testWindowedShortfall = windowedShortfall(testResult, through: resolveIndex)
            if testWindowedShortfall <= 1 {
                message += " Early access to \(retirementAsset.name) (~10% penalty) could cover the whole gap until \(resolveCalendarYear)."
            } else if testWindowedShortfall < originalWindowedShortfall - 50 {
                message += " Early access to \(retirementAsset.name) (~10% penalty) could help, though it likely wouldn't fully close the gap alone."
            } else {
                message += " Your real estate doesn't have enough equity above its mortgage to help until closer to when it's already planned to sell, and early 401(k) access alone wouldn't be enough either. Consider a cash buffer to help bridge this window, or a spending adjustment."
            }
        } else {
            message += " Consider a cash buffer to help bridge this window."
        }

        return PlanTip(icon: "hourglass", title: "Temporary gap ahead", message: message)
    }

    // MARK: - Scenario: overall feasibility — quantified income gap + spending fix (red only)

    private static func incomeGapTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        guard let runOutIndex = result.yearsUntilMoneyRunsOut else { return nil }
        let runOutCalendarYear = currentYear + runOutIndex

        let representativeYear = result.yearByYear.first(where: { $0.yearIndex == runOutIndex + 1 })
            ?? result.yearByYear.first(where: { $0.yearIndex == runOutIndex })

        guard let yearData = representativeYear, yearData.unmetShortfall > 0 else { return nil }

        let formattedGap = yearData.unmetShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        var message = "By \(runOutCalendarYear), your available assets run out. From then on, covering your planned spending would take about \(formattedGap)/year in additional income."

        let adjustment = ProjectionEngine.solveMonthlySpendingAdjustment(for: profile)
        let newMonthly = max(profile.spending.variableMonthlySpending + adjustment, 0)
        // Only mention a spending cut when it leaves a livable amount.
        if adjustment < -1, newMonthly >= profile.spending.variableMonthlySpending * minimumSpendingShareAfterCut {
            let formattedCut = abs(adjustment).formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedNewMonthly = newMonthly.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedNewAnnual = (newMonthly * 12).formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            message += " Alternatively, cutting flexible spending by about \(formattedCut)/mo — to roughly \(formattedNewMonthly)/mo (\(formattedNewAnnual)/yr) — could make your plan work without selling assets early or tapping your 401(k)."
        }

        return PlanTip(icon: "exclamationmark.triangle", title: "Is your plan feasible?", message: message)
    }

    // MARK: - Scenario: selling real estate sooner (first-choice structural fix)

    /// Now reports THREE possible outcomes instead of two: fully resolves, buys
    /// extra years (red only, where there's a permanent run-out to measure
    /// against), or — new — meaningfully reduces the shortfall without fully
    /// fixing it. That third case is exactly what was missing before: a lever
    /// that helps but isn't enough alone used to produce no tip at all.
    // MARK: - Scenario: selling real estate sooner — the trade-off, not just whether it "helps"

    /// Same principle as the 401(k) withdrawal tip: shows selling sooner as
    /// a real, weighable option whenever there's a gap to test it against,
    /// regardless of whether doing so is enough to fully close it. Nothing
    /// here is invented — the "did the shortfall disappear" and "what
    /// happens to the plan's overall balance/status" figures are both read
    /// directly off the two full projections that already get computed.
    private static func earlierSaleTips(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> [PlanTip] {
        guard result.status == .warning || result.status == .red else { return [] }
        guard let firstShortfall = result.firstShortfallYear else { return [] }
        let shortfallCalendarYear = currentYear + firstShortfall
        let resolveIndex = recoveryYearIndex(result, after: firstShortfall)
        let resolveCalendarYear = currentYear + resolveIndex

        var tips: [PlanTip] = []

        for asset in profile.assets where asset.category == .realEstate {
            // Skip entirely if this property is already planned to sell
            // anywhere at or before the gap's recovery point — whether
            // before the gap even starts, or sometime within it. Either
            // way, the base plan already accounts for that sale inside the
            // relevant window, so "selling sooner" isn't actually a new
            // lever — it's re-timing an already-planned event, and (since
            // an earlier sale trades away appreciation) can even make
            // things worse rather than better. Suggesting it here would be
            // misleading.
            if let saleYear = asset.plannedSaleYear, saleYear <= resolveCalendarYear { continue }

            var testProfile = profile
            guard let idx = testProfile.assets.firstIndex(where: { $0.id == asset.id }) else { continue }
            testProfile.assets[idx].plannedSaleYear = shortfallCalendarYear

            let testResult = ProjectionEngine.project(profile: testProfile)
            let originalPlanDescription = asset.plannedSaleYear.map { String($0) } ?? "no current sale date"
            let gapFullyResolved = testResult.firstShortfallYear == nil
            let remainingShortfall = windowedShortfall(testResult, through: resolveIndex)
            let planEndYear = currentYear + (result.yearByYear.last?.yearIndex ?? 0)

            var message = "Selling \(asset.name) by \(shortfallCalendarYear) — instead of \(originalPlanDescription) — "
            if gapFullyResolved {
                message += "could fully resolve this shortfall."
            } else {
                let formattedRemaining = remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
                message += "would help, but about \(formattedRemaining) of the shortfall would still remain."
            }
            let formattedOriginalBalance = result.endingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedNewBalance = testResult.endingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            message += " By \(planEndYear), your projected balance would go from \(formattedOriginalBalance) to \(formattedNewBalance)."
            if testResult.status != result.status {
                message += " That's also enough to change your plan's overall status from \(statusLabel(result.status)) to \(statusLabel(testResult.status))."
            }

            tips.append(PlanTip(
                icon: "house",
                title: "Selling sooner could help",
                message: message,
                impactComparison: PlanTipImpactComparison(baseYearByYear: result.yearByYear, testYearByYear: testResult.yearByYear, currentYear: currentYear),
                saleTradeOff: PlanTipSaleTradeOff(
                    saleYear: shortfallCalendarYear,
                    gapFullyResolved: gapFullyResolved,
                    remainingShortfall: remainingShortfall,
                    originalOverallEndingBalance: result.endingBalance,
                    newOverallEndingBalance: testResult.endingBalance,
                    originalStatus: result.status,
                    newStatus: testResult.status,
                    planEndYear: planEndYear
                )
            ))
        }

        return tips
    }

    // MARK: - Scenario: 401(k) early withdrawal — the trade-off, not just whether it "helps"

    /// Shows early 401(k) access as a real, weighable option whenever the
    /// gap actually causes this asset to be tapped early — regardless of
    /// whether doing so is strictly necessary to close the gap. The point
    /// isn't "does this fix the plan" (that's what fully-resolves gating
    /// used to check, and it hid the option entirely whenever the gap
    /// would've closed on its own anyway) — it's showing the concrete cost:
    /// how much gets withdrawn, what the penalty and tax bill is, and how
    /// much smaller this account (and the overall plan) ends up as a
    /// result. All of it read directly from the test projection's own
    /// asset snapshots — no separate calculation invented here.
    private static func earlyWithdrawalTips(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> [PlanTip] {
        guard result.status == .warning || result.status == .red else { return [] }
        guard let firstShortfall = result.firstShortfallYear else { return [] }

        var tips: [PlanTip] = []
        let resolveIndex = result.yearsUntilMoneyRunsOut ?? recoveryYearIndex(result, after: firstShortfall)
        let gapYearIndices = Set(result.yearByYear.filter { $0.yearIndex >= firstShortfall && $0.yearIndex < resolveIndex && $0.unmetShortfall > 1 }.map(\.yearIndex))

        for asset in profile.assets where asset.category == .retirement401k {
            let testResult = ProjectionEngine.project(profile: profile, earlyAccess401kAssetID: asset.id)

            var totalWithdrawn: Double = 0
            var totalPenaltyAndTax: Double = 0
            for year in testResult.yearByYear where gapYearIndices.contains(year.yearIndex) {
                if let snapshot = year.assetSnapshots.first(where: { $0.assetID == asset.id }) {
                    totalWithdrawn += max(-snapshot.netContribution, 0)
                    totalPenaltyAndTax += snapshot.taxPaid
                }
            }

            // If this asset genuinely wasn't tapped during the gap window
            // (e.g. another asset covered it instead), a trade-off card
            // would show all zeros and just be noise — skip it.
            guard totalWithdrawn > 1 else { continue }

            // A card whose numbers don't move ("$20,000 → $20,000") is noise:
            // only show it when the withdrawal actually changes the outcome —
            // less unpaid shortfall, a later run-out, or a better status.
            let shortfallImprovement = totalUnmetShortfall(result) - totalUnmetShortfall(testResult)
            let runOutBefore = result.yearsUntilMoneyRunsOut ?? Int.max
            let runOutAfter = testResult.yearsUntilMoneyRunsOut ?? Int.max
            let endingImprovement = testResult.endingBalance - result.endingBalance
            let changesOutcome = shortfallImprovement > 1 || runOutAfter > runOutBefore
                || testResult.status != result.status || endingImprovement > 1
            guard changesOutcome else { continue }

            // Two people can each have an account called "401k": add the
            // owner's name so the cards (and messages) can be told apart.
            let sameNameCount = profile.assets.filter { $0.category == .retirement401k && $0.name == asset.name }.count
            let assetLabel = sameNameCount > 1 && asset.ownerID != nil
                ? "\(asset.name) (\(profile.ownerName(for: asset.ownerID)))"
                : asset.name

            let assetBalanceWithout = result.yearByYear.last?.assetSnapshots.first(where: { $0.assetID == asset.id })?.endingBalance ?? 0
            let assetBalanceWith = testResult.yearByYear.last?.assetSnapshots.first(where: { $0.assetID == asset.id })?.endingBalance ?? 0
            let overallReduction = max(result.endingBalance - testResult.endingBalance, 0)
            let planEndYear = currentYear + (result.yearByYear.last?.yearIndex ?? 0)

            let formattedWithdrawn = totalWithdrawn.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedPenalty = totalPenaltyAndTax.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedOriginalBalance = result.endingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedNewBalance = testResult.endingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))

            var message = "Pulling \(formattedWithdrawn) from \(assetLabel) early to help cover expenses would cost about \(formattedPenalty) in penalty and taxes (~10% penalty plus ordinary income tax)."
            if abs(endingImprovement) >= 1 {
                message += " By \(planEndYear), your projected balance would go from \(formattedOriginalBalance) to \(formattedNewBalance)."
            } else if shortfallImprovement > 1 {
                message += " It would cover about \(shortfallImprovement.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))) of the shortfall."
            }
            if testResult.status != result.status {
                message += " That's also enough to change your plan's overall status from \(statusLabel(result.status)) to \(statusLabel(testResult.status))."
            }
            message += " Worth a conversation with a tax advisor before deciding."

            tips.append(PlanTip(
                icon: "banknote",
                title: "Early withdrawal from \(assetLabel)",
                message: message,
                impactComparison: PlanTipImpactComparison(baseYearByYear: result.yearByYear, testYearByYear: testResult.yearByYear, currentYear: currentYear),
                withdrawalTradeOff: PlanTipWithdrawalTradeOff(
                    totalWithdrawn: totalWithdrawn,
                    penaltyAndTaxCost: totalPenaltyAndTax,
                    assetBalanceAtPlanEndWithWithdrawal: assetBalanceWith,
                    assetBalanceAtPlanEndWithoutWithdrawal: assetBalanceWithout,
                    overallEndingBalanceReduction: overallReduction,
                    originalOverallEndingBalance: result.endingBalance,
                    newOverallEndingBalance: testResult.endingBalance,
                    originalStatus: result.status,
                    newStatus: testResult.status,
                    planEndYear: planEndYear
                )
            ))
        }

        return tips
    }

    // MARK: - Scenario: neither alone is enough, but both together work

    /// This is the exact gap that was missing: a scenario where selling real
    /// estate alone helps but isn't enough, early 401(k) access alone helps but
    /// isn't enough, yet doing BOTH together resolves the plan. Only surfaces
    /// when that's genuinely true — checks that neither lever alone already
    /// fully resolves things (in which case this combined tip would be
    /// redundant) before testing the combination.
    private static func combinedFixTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        guard result.status == .warning || result.status == .red else { return nil }
        guard let firstShortfall = result.firstShortfallYear else { return nil }
        let shortfallCalendarYear = currentYear + firstShortfall

        guard let realEstateAsset = profile.assets.first(where: {
            $0.category == .realEstate && ($0.plannedSaleYear == nil || $0.plannedSaleYear! > shortfallCalendarYear)
        }) else { return nil }
        guard let retirementAsset = profile.assets.first(where: { $0.category == .retirement401k }) else { return nil }

        var realEstateOnlyProfile = profile
        guard let reIdx = realEstateOnlyProfile.assets.firstIndex(where: { $0.id == realEstateAsset.id }) else { return nil }
        realEstateOnlyProfile.assets[reIdx].plannedSaleYear = shortfallCalendarYear
        let realEstateOnlyResult = ProjectionEngine.project(profile: realEstateOnlyProfile)

        let retirementOnlyResult = ProjectionEngine.project(profile: profile, earlyAccess401kAssetID: retirementAsset.id)

        let realEstateAloneResolves = evaluateImpact(original: result, test: realEstateOnlyResult).fullyResolves
        let retirementAloneResolves = evaluateImpact(original: result, test: retirementOnlyResult).fullyResolves
        guard !realEstateAloneResolves && !retirementAloneResolves else { return nil }

        var combinedProfile = profile
        combinedProfile.assets[reIdx].plannedSaleYear = shortfallCalendarYear
        let combinedResult = ProjectionEngine.project(profile: combinedProfile, earlyAccess401kAssetID: retirementAsset.id)
        guard evaluateImpact(original: result, test: combinedResult).fullyResolves else { return nil }

        return PlanTip(
            icon: "exclamationmark.2",
            title: "Both together could work",
            message: "Neither option fully covers this shortfall on its own, but selling \(realEstateAsset.name) by \(shortfallCalendarYear) AND accessing \(retirementAsset.name) early — despite its ~10% penalty — together could resolve it, based on your current plan."
        )
    }

    // MARK: - Scenario: a spending cut alone could close the gap (red, standalone card)

    // MARK: - Scenario: idle cash sitting at 0% — no real downside to this one

    /// Checking accounts always earn 0% in this model (every growth-rate
    /// preset agrees on that), so any balance meaningfully above the
    /// liquidity floor is a pure loss with no offsetting benefit. Unlike
    /// every other tip in this file, this one trades away nothing — moving
    /// the excess to savings is strictly better regardless of whether it
    /// closes the gap on its own.
    // MARK: - Scenario: idle cash sitting at 0% — no real downside to savings; stocks is a real trade-off

    /// Shared logic for sweeping excess checking into ONE destination
    /// category. Uses windowedShortfall consistently — the SAME metric for
    /// every destination — which matters: an earlier version compared
    /// "balance at the base plan's recovery point" for stocks specifically,
    /// which is unreliable once the destination itself shifts WHEN the gap
    /// recovers (as stocks did here, pushing recovery from 2031 to 2034).
    /// Comparing shortfall reduction directly sidesteps that entirely.
    private static func idleCashSweepTip(
        profile: FinancialProfile,
        result: ProjectionResult,
        currentYear: Int,
        destinationCategory: AssetCategory,
        destinationLabel: String,
        icon: String,
        titleSuffix: String,
        riskDisclaimer: String?
    ) -> PlanTip? {
        guard result.status == .warning || result.status == .red else { return nil }
        guard let firstShortfall = result.firstShortfallYear else { return nil }

        let checkingAssets = profile.assets.filter { $0.category == .checking }
        let checkingBalance = checkingAssets.reduce(0.0) { $0 + $1.balance }
        let floor = profile.liquiditySettings.checkingFloor
        let totalExcess = checkingAssets.reduce(0.0) { total, asset in total + max(asset.balance - floor, 0) }
        guard totalExcess > 1000 else { return nil }

        let resolveIndex: Int
        if result.status == .warning {
            resolveIndex = recoveryYearIndex(result, after: firstShortfall)
        } else {
            resolveIndex = result.yearByYear.last?.yearIndex ?? firstShortfall
        }

        let growthRate = destinationCategory == .savings ? AssetCategory.savings.defaultGrowthRate : AssetCategory.stocks.defaultGrowthRate

        var testProfile = profile
        let destinationID: UUID
        if let existing = profile.assets.first(where: { $0.category == destinationCategory }) {
            destinationID = existing.id
        } else {
            let newAsset = Asset(name: destinationLabel, category: destinationCategory, balance: 0, annualGrowthRate: growthRate)
            testProfile.assets.append(newAsset)
            destinationID = newAsset.id
        }
        let testResult = ProjectionEngine.project(profile: testProfile, sweepExcessCheckingToAssetID: destinationID)

        // Each destination's OWN recovery point — the gap may resolve at a
        // different year once this sweep changes the trajectory (stocks
        // pushed it from 2031 to 2034 in testing), so the windowed sum
        // below is measured through whichever point actually applies here,
        // not the base plan's original recovery index.
        let testResolveIndex: Int
        if result.status == .warning {
            testResolveIndex = testResult.firstShortfallYear.map { recoveryYearIndex(testResult, after: $0) } ?? resolveIndex
        } else {
            testResolveIndex = resolveIndex
        }
        let windowEnd = max(resolveIndex, testResolveIndex)

        let originalShortfall: Double
        let remainingShortfall: Double
        let gapFullyResolved: Bool
        if result.status == .warning {
            originalShortfall = windowedShortfall(result, through: windowEnd)
            remainingShortfall = windowedShortfall(testResult, through: windowEnd)
            gapFullyResolved = remainingShortfall < 1
        } else {
            originalShortfall = totalUnmetShortfall(result)
            remainingShortfall = totalUnmetShortfall(testResult)
            gapFullyResolved = testResult.yearsUntilMoneyRunsOut == nil
        }
        // The actual amount this closes — NOT the principal swept, which
        // is a different (often much larger) number. Showing the raw
        // excess as if it were the shortfall reduction was a real earlier
        // bug here.
        let shortfallReduction = max(originalShortfall - remainingShortfall, 0)
        // Scoped to windowEnd — the same gap-relevant boundary already used
        // for the shortfall comparison above, not the full 30+ year plan
        // end. Using the full plan end here was the earlier bug: it let
        // decades of unrelated compounding leak into a number that's
        // supposed to answer "what does this earn during the gap years."
        let baseBalanceAtWindowEnd = result.yearByYear.first(where: { $0.yearIndex == windowEnd })?.endingBalance ?? result.endingBalance
        let testBalanceAtWindowEnd = testResult.yearByYear.first(where: { $0.yearIndex == windowEnd })?.endingBalance ?? testResult.endingBalance
        let planEndBalanceIncrease = max(testBalanceAtWindowEnd - baseBalanceAtWindowEnd, 0)

        let formattedChecking = checkingBalance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        let formattedFloor = floor.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        let formattedExcess = totalExcess.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        let formattedIncrease = planEndBalanceIncrease.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))

        var message = "You have \(formattedChecking) in checking — \(formattedExcess) of that sits above your \(formattedFloor) liquidity buffer, earning 0% doing nothing. "
        message += "Actively sweeping that excess into \(destinationLabel.lowercased()) whenever it's not needed — and pulling it back only when it is — "
        if gapFullyResolved {
            message += result.status == .warning ? "could fully close this gap." : "could make your plan work without running out."
        } else if shortfallReduction > 1 {
            let formattedReduction = shortfallReduction.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let formattedRemaining = remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            if result.status == .warning {
                message += "could reduce the gap by about \(formattedReduction), leaving about \(formattedRemaining) still short."
            } else {
                message += "could reduce how much you're short at retirement by about \(formattedReduction), leaving about \(formattedRemaining) still short."
            }
        } else if planEndBalanceIncrease > 1 {
            if result.status == .warning {
                message += "wouldn't meaningfully close the gap on its own, but it's still about \(formattedIncrease) extra by the time the gap resolves — no reason to leave that on the table."
            } else {
                message += "wouldn't fix the shortfall on its own, but it's still about \(formattedIncrease) extra toward retirement — no reason to leave that on the table."
            }
        } else {
            message += "wouldn't meaningfully change the outcome here."
        }
        if let riskDisclaimer {
            message += " " + riskDisclaimer
        }

        return PlanTip(
            icon: icon,
            title: "Idle cash → \(titleSuffix)",
            message: message,
            impactComparison: PlanTipImpactComparison(baseYearByYear: result.yearByYear, testYearByYear: testResult.yearByYear, currentYear: currentYear),
            idleCashInfo: PlanTipIdleCashInfo(
                checkingBalance: checkingBalance,
                bufferAmount: floor,
                excessAmount: totalExcess,
                destinationLabel: destinationLabel,
                growthRate: growthRate,
                gapFullyResolved: gapFullyResolved,
                shortfallReduction: shortfallReduction,
                remainingShortfall: remainingShortfall,
                planEndBalanceIncrease: planEndBalanceIncrease
            )
        )
    }

    private static func idleCashSavingsTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        idleCashSweepTip(
            profile: profile, result: result, currentYear: currentYear,
            destinationCategory: .savings, destinationLabel: "Savings",
            icon: "arrow.left.arrow.right.circle", titleSuffix: "savings — no downside",
            riskDisclaimer: nil
        )
    }

    private static func idleCashStocksTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        idleCashSweepTip(
            profile: profile, result: result, currentYear: currentYear,
            destinationCategory: .stocks, destinationLabel: "Stocks",
            icon: "chart.line.uptrend.xyaxis.circle", titleSuffix: "stocks — higher potential, real risk",
            riskDisclaimer: "Unlike savings, this comes with real market risk — a downturn could mean less is available exactly when it's needed."
        )
    }

    // MARK: - Scenario: extra income — the least constrained lever, but the hardest to actually secure

    /// Unlike spending (floored at zero) or a sale/withdrawal (bounded by
    /// what the asset is worth), additional income has no natural ceiling
    /// in the model — so this always finds SOME amount that closes the
    /// gap. That's exactly why it's honest to note explicitly: the number
    /// itself is guaranteed to work, but finding that income in real life
    /// is the hard part, which the message says outright rather than
    /// implying this is as straightforward as a spending cut.
    private static func additionalIncomeTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        guard result.status == .warning || result.status == .red else { return nil }
        guard let firstShortfall = result.firstShortfallYear else { return nil }

        let resolveIndex: Int
        if result.status == .warning {
            resolveIndex = recoveryYearIndex(result, after: firstShortfall)
        } else {
            resolveIndex = result.yearByYear.last?.yearIndex ?? 0
        }

        let neededAnnualIncome = ProjectionEngine.solveAdditionalIncomeForGap(for: profile, startYearIndex: firstShortfall, throughYearIndex: resolveIndex)
        guard neededAnnualIncome > 1 else { return nil }
        // Above roughly what part-time work or consulting can bring in, this
        // stops being a realistic lever ("$133k/yr extra") — leave it out
        // rather than suggest something nobody can act on.
        guard neededAnnualIncome <= realisticExtraIncomeCap else { return nil }

        let formattedIncome = neededAnnualIncome.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        let shortfallCalendarYear = currentYear + firstShortfall
        let outcomePhrase = result.status == .warning ? "could close this gap entirely" : "could make your plan work without running out"

        return PlanTip(
            icon: "dollarsign.circle",
            title: "Extra income could help",
            message: "An extra \(formattedIncome)/yr starting around \(shortfallCalendarYear) — part-time work, consulting, rental income, or similar — \(outcomePhrase). Worth being realistic about whether that's achievable before counting on it.",
            suggestedScenario: LifeScenario(
                name: "Extra income",
                startYear: currentYear,
                newIncomeSources: [ScenarioIncomeAdjustment(label: "Additional Income", annualAmount: neededAnnualIncome)]
            ),
            outcome: .fullyResolves(byYear: shortfallCalendarYear)
        )
    }

    // MARK: - Scenario: reducing variable spending — the trade-off, not just whether it "helps"

    /// Uses the solver that matches the actual question for each status:
    /// for a temporary gap (warning), solveMonthlySpendingAdjustmentForGap
    /// finds the cut that closes that SPECIFIC window; for a permanent
    /// shortfall (red), solveMonthlySpendingAdjustment finds the cut that
    /// avoids ever running out. Same "always show the real impact"
    /// philosophy as the sale/withdrawal tips above — no gating on whether
    /// the cut alone is enough to fully solve things.
    private static func spendingCutTip(profile: FinancialProfile, result: ProjectionResult, currentYear: Int) -> PlanTip? {
        guard result.status == .warning || result.status == .red else { return nil }

        let adjustment: Double
        let resolveIndex: Int
        if result.status == .warning {
            guard let firstShortfall = result.firstShortfallYear else { return nil }
            resolveIndex = recoveryYearIndex(result, after: firstShortfall)
            adjustment = ProjectionEngine.solveMonthlySpendingAdjustmentForGap(for: profile, throughYearIndex: resolveIndex)
        } else {
            resolveIndex = result.yearByYear.last?.yearIndex ?? 0
            adjustment = ProjectionEngine.solveMonthlySpendingAdjustment(for: profile)
        }
        guard adjustment < -1 else { return nil }

        // adjustment is already a MONTHLY figure (both solvers return
        // lowDelta / 12) — no further division here.
        let newMonthlySpending = max(profile.spending.variableMonthlySpending + adjustment, 0)
        let formattedCut = abs(adjustment).formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))

        var testProfile = profile
        testProfile.spending.variableMonthlySpending = newMonthlySpending
        let testResult = ProjectionEngine.project(profile: testProfile)

        let gapFullyResolved: Bool
        let remainingShortfall: Double
        if result.status == .warning {
            remainingShortfall = windowedShortfall(testResult, through: resolveIndex)
            gapFullyResolved = remainingShortfall < 1
        } else {
            gapFullyResolved = testResult.yearsUntilMoneyRunsOut == nil
            remainingShortfall = totalUnmetShortfall(testResult)
        }

        // If the solver had to cut flexible spending down to essentially
        // nothing to get here, "$0/mo" isn't a realistic recommendation —
        // it means even eliminating ALL discretionary spending doesn't
        // solve it. Rephrase around that fact instead of presenting it as
        // an actionable suggestion, and don't offer a scenario for it.
        let cutsToZero = newMonthlySpending < 1

        // A cut that leaves almost nothing to live on isn't a real option.
        // Don't show "cut spending to $0/mo"; other levers carry the advice.
        let keepsRealisticSpending = newMonthlySpending >= profile.spending.variableMonthlySpending * minimumSpendingShareAfterCut
        guard !cutsToZero, keepsRealisticSpending else { return nil }

        let message: String
        if cutsToZero {
            let formattedRemaining = remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            message = "Even cutting all flexible spending to $0/mo wouldn't fully close this — you'd still be about \(formattedRemaining) short. Worth looking at other levers alongside this one."
        } else if gapFullyResolved {
            message = "Reducing flexible spending by about \(formattedCut)/mo " + (result.status == .warning ? "could close this gap entirely." : "could make your plan work without running out.")
        } else {
            let formattedRemaining = remainingShortfall.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            message = "Reducing flexible spending by about \(formattedCut)/mo would help, but about \(formattedRemaining) of the shortfall would still remain."
        }

        return PlanTip(
            icon: "arrow.down.circle",
            title: "Reducing spending could help",
            message: message,
            suggestedScenario: cutsToZero ? nil : LifeScenario(
                name: "Reduced spending",
                startYear: currentYear,
                newMonthlyVariableSpending: newMonthlySpending
            ),
            spendingTradeOff: PlanTipSpendingTradeOff(
                monthlyCutAmount: abs(adjustment),
                gapFullyResolved: gapFullyResolved,
                remainingShortfall: remainingShortfall
            )
        )
    }

    // MARK: - Scenario: consistent over/under spending pattern (NOT gated by plan status)

    /// Checks for 3 consecutive months all notably over — or all notably
    /// under — budget. Unlike every other tip in this file, this is
    /// deliberately NOT gated to a non-green plan status: drifting from your
    /// spending baseline is worth surfacing regardless of how healthy the
    /// plan currently looks, since a green plan can quietly stop being
    /// accurate if the real spending baseline has moved.
    static func spendingPatternTip(spendingHistory: [MonthlySpendingRecord], monthlyBudget: Double) -> PlanTip? {
        let recent = spendingHistory.sorted { $0.monthKey > $1.monthKey }.prefix(3)
        guard recent.count == 3 else { return nil }

        let diffs = recent.map { $0.amount - monthlyBudget }
        let allOver = diffs.allSatisfy { $0 > 50 }
        let allUnder = diffs.allSatisfy { $0 < -50 }
        guard allOver || allUnder else { return nil }

        let avgDiff = diffs.reduce(0, +) / Double(diffs.count)
        let formattedDiff = abs(avgDiff).formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))

        if allOver {
            return PlanTip(
                icon: "arrow.up.circle",
                title: "Consistently over budget",
                message: "You've been over budget for 3 months running — about \(formattedDiff)/mo on average. If this is your new normal rather than a rough patch, consider updating your Variable Spending baseline so your plan reflects it accurately."
            )
        } else {
            return PlanTip(
                icon: "arrow.down.circle",
                title: "Consistently under budget",
                message: "You've been under budget for 3 months running — about \(formattedDiff)/mo on average. If this holds, you may have more room in your plan than it currently assumes."
            )
        }
    }
}
