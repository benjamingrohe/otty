import Foundation

// MARK: - Per-asset year snapshot

nonisolated struct AssetYearSnapshot: Identifiable {
    var id: UUID { assetID }
    var assetID: UUID
    var assetName: String
    var category: AssetCategory
    var startingBalance: Double
    var growth: Double
    var mortgagePayoff: Double  // > 0 only in a real estate asset's sale year
    var netContribution: Double // positive = surplus added; negative = gross amount withdrawn
    var taxPaid: Double
    var endingBalance: Double   // gross value (for real estate pre-sale, this is BEFORE mortgage payoff)
    var equity: Double          // net-worth contribution: same as endingBalance, except real estate
                                 // pre-sale shows value minus estimated remaining mortgage
    var isAvailable: Bool       // false = real estate not yet sold (locked, not spendable)
    var yearsLockedRemaining: Int // 0 if available now; otherwise years until it unlocks
}

// MARK: - Per-income-source year snapshot

nonisolated struct IncomeYearSnapshot: Identifiable {
    var id: UUID { sourceID }
    var sourceID: UUID
    var sourceName: String
    var amount: Double
    var isActive: Bool
}

// MARK: - One year's snapshot in the simulation

nonisolated struct FixedExpenseYearSnapshot: Identifiable {
    var id: UUID
    var name: String
    var amount: Double  // this year's actual amount — inflation and the spending-curve multiplier already applied, so these sum to totalSpending alongside variableSpendingThisYear
}

nonisolated struct YearProjection: Identifiable {
    var id: Int { yearIndex }
    var yearIndex: Int
    var startingBalance: Double
    var totalIncome: Double
    var totalSpending: Double
    var investmentGrowth: Double
    var totalTaxPaid: Double
    var unmetShortfall: Double  // > 0 = income + available assets couldn't cover spending this year
    var couldCoverWithLockedRealEstate: Bool  // true if locked real estate equity would have covered the shortfall
    var couldCoverWithLockedEarly401k: Bool   // true if locked (pre-60) 401k balance would have covered it
    var endingBalance: Double   // equity-based total net worth at year end
    var assetSnapshots: [AssetYearSnapshot]
    var incomeSnapshots: [IncomeYearSnapshot]
    var fixedExpenseSnapshots: [FixedExpenseYearSnapshot] = []
    var variableSpendingThisYear: Double = 0
    // Unpaid bills carried forward at year end (cumulative). A gap year's unmet
    // spending doesn't vanish: later surpluses or withdrawals must repay it first.
    // unmetShortfall stays the NEW shortfall added this year, so sums of it are unchanged.
    var outstandingShortfall: Double = 0
}

// MARK: - The overall result of running a projection

nonisolated struct ProjectionResult {
    var yearByYear: [YearProjection]
    var yearsUntilMoneyRunsOut: Int?    // PERMANENT run-out (nil = recovers, or never fails)
    var firstShortfallYear: Int?        // first year of ANY unmet shortfall, even a temporary one
    var endingBalance: Double
    var goalMet: Bool
    var status: RunwayStatus
    var hasLockedResourceConflict: Bool         // true = the plan would technically have enough,
                                                 // but only via early access to locked assets
    var lockedConflictInvolvesRealEstate: Bool
    var lockedConflictInvolvesEarly401k: Bool

    /// The yearIndex a temporary gap actually recovers by — the year after
    /// the LAST year with a real shortfall. nil if there's no shortfall at
    /// all, or if the shortfall never resolves (permanent run-out). Matches
    /// PlanTipsEngine's own recoveryYearIndex logic exactly, so the status
    /// tile and the tip card never disagree about when a gap ends.
    var shortfallRecoveryYearIndex: Int? {
        guard let firstShortfallYear else { return nil }
        let lastShortfallIndex = yearByYear
            .filter { $0.yearIndex >= firstShortfallYear && ($0.unmetShortfall > 1 || $0.outstandingShortfall > 1) }
            .map { $0.yearIndex }
            .max()
        guard let lastShortfallIndex else { return nil }
        let recoveryIndex = lastShortfallIndex + 1
        // If the shortfall runs all the way to (or past) the last modeled
        // year, it never actually recovers within the plan — that's a
        // permanent run-out, not a temporary gap, so this should read nil.
        let maxModeledYear = yearByYear.map(\.yearIndex).max() ?? recoveryIndex
        return recoveryIndex <= maxModeledYear ? recoveryIndex : nil
    }
}

nonisolated enum RunwayStatus: Codable {
    case green, yellow, warning, red
    // warning = the plan recovers long-term, but there's a real near-term gap that
    // needs addressing (e.g. via early real estate sale or early 401k access) —
    // distinct from red, which never recovers by the end of the plan.
}

// MARK: - The engine itself

nonisolated struct ProjectionEngine {

    /// Where a surplus goes when the plan has no account that could hold it.
    private static let looseCashAssetID = UUID(uuidString: "00000000-0000-0000-0000-0000000CA540")!

    /// - Parameter scenario: a what-if whose income and spending changes replace the plan's own during
    ///   the years it covers. Everything else (balances, mortgages, unpaid bills) simply carries on
    ///   from one year to the next, because it is one run.
    static func project(profile: FinancialProfile, scenario: LifeScenario? = nil, earlyAccess401kAssetID: UUID? = nil, earlyAccess401kFromYearIndex: Int? = nil, sweepExcessCheckingToAssetID: UUID? = nil, oneTimeCashEvents: [Int: Double] = [:]) -> ProjectionResult {
        let currentCalendarYear = Calendar.current.component(.year, from: Date())

        // Life events the person expects ("I expect this" on the Plan timeline)
        // are part of the real plan, so they apply to every projection.
        var profile = profile
        var oneTimeCashEvents = oneTimeCashEvents
        if let planned = LifeEventProjectionAdapter.planned(profile, currentYear: currentCalendarYear) {
            profile = planned.profile
            for (yearIndex, amount) in planned.oneTimeCashEvents {
                oneTimeCashEvents[yearIndex, default: 0] += amount
            }
        }

        // Someone with an income but no savings, brokerage or other account still saves what they
        // don't spend. Without somewhere to put it, every surplus would disappear.
        if !profile.assets.contains(where: { $0.category != .realEstate && $0.category != .retirement401k }) {
            profile.assets.append(Asset(id: looseCashAssetID, name: "Cash", category: .other, balance: 0, annualGrowthRate: 0))
        }

        // During a what-if's years, income and spending come from here instead.
        let scenarioProfile = scenario.map { $0.applied(to: profile) }

        // Tolerance below which a leftover "shortfall" is treated as floating-point
        // rounding noise (from the tax gross-up math), not a genuine shortfall.
        let shortfallTolerance: Double = 1.0

        // Approximates the real ~10% federal early-withdrawal penalty, applied
        // only when earlyAccess401kAssetID is set (a "what-if" simulation used by
        // the plan tips engine — never during the normal, real plan projection).
        let earlyWithdrawalPenaltyRate: Double = profile.country.earlyWithdrawalPenaltyRate
        let country = profile.country
        let unlockAge = country.retirementAccountUnlockAge

        let household = profile.household
        let totalYears = household.totalPlanYears
        let referencePerson = household.people.first
        let isMarried = household.type == .couple

        // A 401(k) the person has chosen to draw early (to bridge a gap) is part of the real plan.
        // A what-if passed in explicitly takes precedence.
        var earlyAccess401kAssetID = earlyAccess401kAssetID
        var earlyAccess401kFromYearIndex = earlyAccess401kFromYearIndex
        if earlyAccess401kAssetID == nil,
           let planned = profile.assets.first(where: { $0.category == .retirement401k && $0.plannedEarlyAccessYear != nil }),
           let year = planned.plannedEarlyAccessYear {
            earlyAccess401kAssetID = planned.id
            earlyAccess401kFromYearIndex = max(year - currentCalendarYear, 0)
        }

        // Precompute each real-estate asset's sale year (years from now).
        var saleYearByAsset: [UUID: Int] = [:]
        for asset in profile.assets where asset.category == .realEstate {
            guard let saleYear = asset.plannedSaleYear else { continue }
            saleYearByAsset[asset.id] = max(saleYear - currentCalendarYear, 0)
        }

        func isAvailable(_ asset: Asset, at yearIndex: Int) -> Bool {
            if let earlyID = earlyAccess401kAssetID, asset.id == earlyID {
                if let fromIndex = earlyAccess401kFromYearIndex {
                    return yearIndex >= fromIndex
                }
                return true
            }
            switch asset.category {
            case .realEstate:
                // A home with no planned sale is never spendable: it can't pay bills
                // unless the person decides to sell it (a what-if or a plan event).
                guard let saleYear = saleYearByAsset[asset.id] else { return false }
                return yearIndex >= saleYear
            case .retirement401k:
                // Locked until age 60 — approximates the real-world 59½ early-withdrawal
                // penalty threshold, rounded up to a whole year since the model works
                // in annual steps.
                let owner = asset.ownerID.flatMap { id in
                    household.people.first(where: { $0.id == id })
                } ?? referencePerson
                guard let owner else { return true }
                return (owner.currentAge + yearIndex) >= unlockAge
            default:
                return true
            }
        }

        // How many more years until this asset unlocks (0 if already available).
        func yearsUntilAvailable(for asset: Asset, at yearIndex: Int) -> Int {
            switch asset.category {
            case .realEstate:
                guard let saleYear = saleYearByAsset[asset.id] else { return 0 }
                return max(saleYear - yearIndex, 0)
            case .retirement401k:
                let owner = asset.ownerID.flatMap { id in
                    household.people.first(where: { $0.id == id })
                } ?? referencePerson
                guard let owner else { return 0 }
                let age = owner.currentAge + yearIndex
                return max(unlockAge - age, 0)
            default:
                return 0
            }
        }

        // Straight-line estimate of remaining mortgage balance at a given year index.
        func estimatedMortgageRemaining(for asset: Asset, at yearIndex: Int) -> Double {
            guard asset.category == .realEstate, asset.mortgageBalance > 0, asset.mortgageYearsRemaining > 0 else { return 0 }
            let fraction = min(Double(yearIndex) / Double(asset.mortgageYearsRemaining), 1.0)
            return asset.mortgageBalance * (1 - fraction)
        }

        // Minimum balance to preserve (not withdraw below) for a given asset category.
        func liquidityFloor(for category: AssetCategory) -> Double {
            switch category {
            case .savings: return profile.liquiditySettings.savingsFloor
            case .checking: return profile.liquiditySettings.checkingFloor
            default: return 0
            }
        }

        // Retirement spending curve ("Go-Go / Slow-Go / No-Go"). Applied as a discount
        // (or, in No-Go, an optional healthcare add-back) on top of the normal
        // inflation-adjusted baseline, based on the primary/first person's age.
        func spendingMultiplier(atAge age: Int) -> Double {
            let phases = profile.spending.phases
            guard phases.useSpendingCurve else { return 1.0 }
            if age < phases.slowGoStartAge {
                return 1.0
            } else if age < phases.noGoStartAge {
                return max(1 - phases.slowGoReductionPercent / 100, 0)
            } else {
                let base = max(1 - phases.noGoReductionPercent / 100, 0)
                return base + phases.lateLifeHealthcareBumpPercent / 100
            }
        }

        var yearByYear: [YearProjection] = []

        var runningBalances: [UUID: Double] = [:]
        for asset in profile.assets {
            runningBalances[asset.id] = asset.balance
        }

        // The single asset that absorbs one-time cash events (life-event
        // windfalls/costs with no natural "which account" of their own) —
        // the first account that isn't a home or a 401(k) (there is always
        // one, see looseCashAssetID above).
        // Prefers a liquid, low-growth account (checking, then savings)
        // over a growth-bearing investment account. A windfall like an
        // inheritance is naturally "money available to spend," not money
        // that gets automatically invested and left untouched — landing
        // it in a high-growth account instead means it can sit there
        // compounding for decades without ever being drawn down for
        // ordinary expenses, producing surprisingly large (though
        // mathematically real) growth that doesn't match how someone
        // would actually expect a windfall to behave.
        let oneTimeCashTargetAssetID = profile.assets.first(where: { $0.category == .checking })?.id
            ?? profile.assets.first(where: { $0.category == .savings })?.id
            ?? profile.assets.first(where: { $0.category != .realEstate && $0.category != .retirement401k })?.id

        // Bills that couldn't be paid in earlier years, still owed (see YearProjection.outstandingShortfall).
        var outstandingShortfall: Double = 0

        for yearIndex in 0...totalYears {
            // One-time life-event cash. A windfall lands in one designated
            // account before anything else this year. A cost is a bill like
            // any other: it is paid below, together with the year's spending,
            // from every account the plan can use, and whatever can't be paid
            // is a shortfall.
            let oneTimeCash = oneTimeCashEvents[yearIndex] ?? 0
            let oneTimeCost = max(-oneTimeCash, 0)
            if oneTimeCash > 0, let targetID = oneTimeCashTargetAssetID {
                runningBalances[targetID, default: 0] += oneTimeCash
            }

            // This year's income and spending: the plan's own, or the what-if's while it runs.
            let duringScenario = scenario?.isActive(in: currentCalendarYear + yearIndex) ?? false
            let yearProfile = duringScenario ? (scenarioProfile ?? profile) : profile

            let startingTotal = runningBalances.values.reduce(0, +)

            // 1. Income for this year, broken down per source. Raw amounts
            // are tracked separately by tax character (ordinary vs. Social
            // Security) so household-level bracket tax can be computed once
            // on the combined taxable total, matching how real progressive
            // tax works — not per-source, which would double-count bracket
            // thresholds across multiple income streams.
            //
            // Everything grows with prices: income is entered in today's money and rises with
            // inflation, the same as spending, and the tax brackets and deduction are indexed too
            // (taxes are worked out in today's money, then scaled back up). Without this, pay stayed
            // flat while spending grew 3% a year, which made anyone still working look far worse off.
            let inflationFactor = pow(1 + profile.spending.annualInflationRate, Double(yearIndex))
            let taxIndex = inflationFactor
            var incomeSnapshots: [IncomeYearSnapshot] = []
            var rawOrdinaryIncome: Double = 0
            var rawSocialSecurityIncome: Double = 0

            for source in yearProfile.incomeSources {
                let owner = source.ownerID.flatMap { id in
                    household.people.first(where: { $0.id == id })
                } ?? referencePerson

                var isActive = false
                var amount: Double = 0

                if let owner {
                    let ownerAge = owner.currentAge + yearIndex
                    isActive = ownerAge >= source.startAge && (source.endAge == nil || ownerAge <= source.endAge!)
                    if isActive {
                        amount = source.annualAmount * inflationFactor
                        if source.incomeType == .socialSecurity {
                            rawSocialSecurityIncome += amount
                        } else {
                            rawOrdinaryIncome += amount
                        }
                    }
                }

                incomeSnapshots.append(IncomeYearSnapshot(
                    sourceID: source.id,
                    sourceName: source.name,
                    amount: amount,
                    isActive: isActive
                ))
            }

            let rawTotalIncome = rawOrdinaryIncome + rawSocialSecurityIncome
            var incomeTaxThisYear: Double = 0
            // Taxable ordinary income already counted this year, so a 401(k)/IRA
            // withdrawal is taxed ON TOP of it (same deduction and brackets used once).
            var ordinaryTaxableBase: Double = 0
            if profile.incomeTaxSettings.applyIncomeTax {
                // Reuses the same ordinary-income bracket calculator already
                // built for retirement withdrawal tax — the underlying math
                // (progressive federal brackets on gross ordinary income) is
                // identical whether the income comes from a 401(k)
                // withdrawal, a salary, or the taxable portion of Social
                // Security; only the source differs.
                let taxableSocialSecurity = rawSocialSecurityIncome * (country.publicPensionTaxablePortion ?? profile.incomeTaxSettings.socialSecurityTaxablePortion)
                let taxableIncome = rawOrdinaryIncome + taxableSocialSecurity
                ordinaryTaxableBase = taxableIncome
                incomeTaxThisYear = TaxCalculator.taxOnRetirementWithdrawal(grossWithdrawal: taxableIncome / taxIndex, isMarried: isMarried, country: country) * taxIndex
            }
            let totalIncome = rawTotalIncome - incomeTaxThisYear

            // 2. Spending this year — each active fixed expense (individually inflated
            // if applicable, and dropped once past its end age) plus variable spending
            // (always inflated), scaled by the retirement spending curve phase if enabled.
            let referenceAgeThisYear = (referencePerson?.currentAge ?? household.simulationStartAge) + yearIndex

            var baselineSpendingThisYear: Double = 0
            var fixedExpenseBaselines: [(id: UUID, name: String, amount: Double)] = []
            for expense in yearProfile.spending.fixedExpenses {
                let isActive = (expense.startAge == nil || referenceAgeThisYear >= expense.startAge!)
                    && (expense.endAge == nil || referenceAgeThisYear <= expense.endAge!)
                guard isActive else { continue }
                let annualAmount = expense.monthlyAmount * 12
                let thisExpenseAmount = expense.inflatesOverTime ? annualAmount * inflationFactor : annualAmount
                fixedExpenseBaselines.append((id: expense.id, name: expense.name, amount: thisExpenseAmount))
                baselineSpendingThisYear += thisExpenseAmount
            }
            let variableBaseline = yearProfile.spending.variableMonthlySpending * 12 * inflationFactor
            baselineSpendingThisYear += variableBaseline

            let spendingCurveMultiplier = spendingMultiplier(atAge: referenceAgeThisYear)
            let spendingThisYear = baselineSpendingThisYear * spendingCurveMultiplier
            // Same multiplier applied proportionally to each piece, so the
            // per-item breakdown sums to spendingThisYear exactly — this is
            // for display (the debug year-by-year detail), not a separate
            // calculation path.
            let fixedExpenseSnapshotsThisYear = fixedExpenseBaselines.map {
                FixedExpenseYearSnapshot(id: $0.id, name: $0.name, amount: $0.amount * spendingCurveMultiplier)
            }
            let variableSpendingThisYearValue = variableBaseline * spendingCurveMultiplier

            // 3. Net cash flow before growth/withdrawal
            let netCashFlow = totalIncome - spendingThisYear
            // Repaying earlier unpaid bills comes before anything else this year. A one-time cost
            // has to be paid on top (it isn't part of totalSpending, which describes a normal year).
            let outstandingBefore = outstandingShortfall
            let netCashFlowAfterDebt = netCashFlow - outstandingBefore - oneTimeCost

            // 4. Grow every asset individually first
            var interimBalances: [UUID: Double] = [:]
            var growthByAsset: [UUID: Double] = [:]
            for asset in profile.assets {
                let sb = runningBalances[asset.id] ?? 0
                let g = max(sb, 0) * asset.annualGrowthRate
                interimBalances[asset.id] = sb + g
                growthByAsset[asset.id] = g
            }

            // 4b. Real estate mortgage payoff and capital gains tax, exactly in
            // the sale year. Tax is approximated using the same gainFraction
            // mechanism already used for stocks (what fraction of the value is
            // gain vs. cost basis), with the standard IRS primary-residence
            // exclusion ($250k single / $500k married) applied before the flat
            // capital gains rate. Simplification: the exclusion is applied to
            // EVERY real estate sale, not just one designated "primary
            // residence" — reasonable for a single property, less precise for a
            // multi-property portfolio.
            var mortgagePayoffByAsset: [UUID: Double] = [:]
            var netContributionByAsset: [UUID: Double] = [:]
            var taxByAsset: [UUID: Double] = [:]

            for asset in profile.assets where asset.category == .realEstate {
                guard let saleYear = saleYearByAsset[asset.id], saleYear == yearIndex else { continue }
                let interim = interimBalances[asset.id] ?? 0
                let mortgageRemaining = estimatedMortgageRemaining(for: asset, at: yearIndex)
                let mortgagePayoffAmount = min(mortgageRemaining, interim)

                let grossGain = interim * asset.gainFraction
                let exclusion = country.homeSaleExclusion(isMarried: isMarried)
                let taxableGain = max(grossGain - exclusion, 0)
                let saleTax = taxableGain * country.capitalGainsRate

                mortgagePayoffByAsset[asset.id] = mortgagePayoffAmount
                taxByAsset[asset.id] = saleTax

                let netProceeds = max(interim - mortgagePayoffAmount - saleTax, 0)
                // Once sold, this is liquid cash, not real estate — leaving
                // it in the same asset slot meant it kept compounding at
                // the original real-estate growth rate indefinitely, which
                // is wrong and made the sale-timing itself barely matter to
                // the long-run projection. Redirect into a savings asset
                // instead (the safest default: most liquid, lowest-risk
                // category) so it grows at savings' own rate from here on.
                // Falls back to leaving it in place only if there's no
                // savings asset to redirect into at all.
                if let savingsAsset = profile.assets.first(where: { $0.category == .savings }) {
                    interimBalances[asset.id] = 0
                    interimBalances[savingsAsset.id] = (interimBalances[savingsAsset.id] ?? 0) + netProceeds
                } else {
                    interimBalances[asset.id] = netProceeds
                }
            }

            var unmetShortfall: Double = 0

            let availableAssets = profile.assets.filter { isAvailable($0, at: yearIndex) }

            if netCashFlowAfterDebt >= 0 {
                outstandingShortfall = 0
                // Surplus: reinvest proportionally across available assets only
                let totalInterim = availableAssets.reduce(0) { $0 + (interimBalances[$1.id] ?? 0) }
                for asset in profile.assets {
                    guard isAvailable(asset, at: yearIndex) else {
                        netContributionByAsset[asset.id] = 0
                        continue
                    }
                    let interim = interimBalances[asset.id] ?? 0
                    let share = totalInterim > 0 ? interim / totalInterim : (availableAssets.isEmpty ? 0 : 1.0 / Double(availableAssets.count))
                    let contribution = netCashFlowAfterDebt * share
                    netContributionByAsset[asset.id] = contribution
                    interimBalances[asset.id] = interim + contribution
                }
            } else {
                var remainingNetNeeded = -netCashFlowAfterDebt

                let taxFreeAssets = availableAssets.filter { $0.category.taxTreatment == .taxFree }
                let capGainsAssets = availableAssets.filter { $0.category.taxTreatment == .taxableCapitalGains }
                let taxDeferredAssets = availableAssets.filter { $0.category.taxTreatment == .taxDeferred }

                // --- Tier 1: tax-free bucket, respecting liquidity floors on savings/checking ---
                func withdrawable(_ asset: Asset) -> Double {
                    let interim = interimBalances[asset.id] ?? 0
                    return max(interim - liquidityFloor(for: asset.category), 0)
                }

                let taxFreeWithdrawable = taxFreeAssets.reduce(0) { $0 + withdrawable($1) }
                if taxFreeWithdrawable > 0 && remainingNetNeeded > 0 {
                    let toWithdraw = min(remainingNetNeeded, taxFreeWithdrawable)
                    for asset in taxFreeAssets {
                        let assetWithdrawable = withdrawable(asset)
                        guard assetWithdrawable > 0 else { continue }
                        let share = assetWithdrawable / taxFreeWithdrawable
                        let withdrawal = toWithdraw * share
                        let interim = interimBalances[asset.id] ?? 0
                        netContributionByAsset[asset.id] = -withdrawal
                        interimBalances[asset.id] = interim - withdrawal
                    }
                    remainingNetNeeded -= toWithdraw
                }

                // --- Tier 2: capital gains bucket (stocks/brokerage) ---
                if remainingNetNeeded > 0 && !capGainsAssets.isEmpty {
                    let capGainsTotal = capGainsAssets.reduce(0) { $0 + (interimBalances[$1.id] ?? 0) }
                    if capGainsTotal > 0 {
                        var totalNetAchieved: Double = 0
                        for asset in capGainsAssets {
                            let interim = interimBalances[asset.id] ?? 0
                            let shareOfNeed = remainingNetNeeded * (interim / capGainsTotal)
                            let grossNeeded = TaxCalculator.grossUpForCapitalGains(netNeeded: shareOfNeed, gainFraction: asset.gainFraction, rate: country.capitalGainsRate)
                            let grossWithdrawal = min(grossNeeded, interim)
                            let tax = grossWithdrawal * asset.gainFraction * country.capitalGainsRate
                            let netReceived = grossWithdrawal - tax

                            netContributionByAsset[asset.id] = -grossWithdrawal
                            taxByAsset[asset.id] = tax
                            interimBalances[asset.id] = interim - grossWithdrawal
                            totalNetAchieved += netReceived
                        }
                        remainingNetNeeded = max(remainingNetNeeded - totalNetAchieved, 0)
                    }
                }

                // --- Tier 3: tax-deferred bucket (401k/IRA), household-level bracket tax ---
                // The gross-up covers income tax only. When a 401(k) is drawn early, the 10% penalty
                // comes on top, so one pass leaves part of the bill unpaid: draw again (a few passes
                // converge) until it's paid or the accounts are empty. Each pass is taxed on top of
                // the withdrawals before it.
                var deferredWithdrawnThisYear: Double = 0
                for _ in 0..<5 {
                    guard remainingNetNeeded > shortfallTolerance, !taxDeferredAssets.isEmpty else { break }
                    let deferredTotal = taxDeferredAssets.reduce(0) { $0 + (interimBalances[$1.id] ?? 0) }
                    guard deferredTotal > 1 else { break }
                    let otherIncome = ordinaryTaxableBase + deferredWithdrawnThisYear
                    // Indexed brackets: work in today's money, then scale back up.
                    let grossNeeded = TaxCalculator.grossUpForOrdinaryIncomeTax(netNeeded: remainingNetNeeded / taxIndex, isMarried: isMarried, otherTaxableIncome: otherIncome / taxIndex, country: country) * taxIndex
                    let grossWithdrawal = min(grossNeeded, deferredTotal)
                    let tax = TaxCalculator.taxOnRetirementWithdrawal(grossWithdrawal: grossWithdrawal / taxIndex, isMarried: isMarried, otherTaxableIncome: otherIncome / taxIndex, country: country) * taxIndex

                    var totalNetReceived: Double = 0
                    for asset in taxDeferredAssets {
                        let interim = interimBalances[asset.id] ?? 0
                        let share = interim / deferredTotal
                        let assetGross = grossWithdrawal * share
                        var assetTax = tax * share

                        // Extra early-withdrawal penalty: only for the account being drawn early
                        // (a what-if, or one the person chose to bridge a gap) while its owner is
                        // still under 60.
                        if let earlyID = earlyAccess401kAssetID, asset.id == earlyID {
                            let owner = asset.ownerID.flatMap { id in
                                household.people.first(where: { $0.id == id })
                            } ?? referencePerson
                            if let owner, (owner.currentAge + yearIndex) < unlockAge {
                                assetTax += assetGross * earlyWithdrawalPenaltyRate
                            }
                        }

                        netContributionByAsset[asset.id] = (netContributionByAsset[asset.id] ?? 0) - assetGross
                        taxByAsset[asset.id] = (taxByAsset[asset.id] ?? 0) + assetTax
                        interimBalances[asset.id] = interim - assetGross
                        totalNetReceived += assetGross - assetTax
                    }
                    deferredWithdrawnThisYear += grossWithdrawal
                    remainingNetNeeded = max(remainingNetNeeded - totalNetReceived, 0)
                }

                // Whatever is still unpaid is carried forward; only the part beyond the
                // debt brought into this year counts as this year's NEW shortfall.
                outstandingShortfall = remainingNetNeeded
                unmetShortfall = max(remainingNetNeeded - outstandingBefore, 0)
            }

            // Optional: sweep any checking balance above its liquidity
            // floor into a designated higher-yield asset, once the year's
            // surplus/deficit is already settled — models an active
            // "don't let cash sit idle" habit rather than a single
            // one-time move. The swept amount stays available to be drawn
            // back out via the normal deficit-withdrawal logic in a later
            // year if needed, since the destination is itself a tier-1,
            // always-available asset.
            if let sweepDestinationID = sweepExcessCheckingToAssetID {
                let checkingFloor = profile.liquiditySettings.checkingFloor
                var totalSwept: Double = 0
                for asset in profile.assets where asset.category == .checking {
                    let interim = interimBalances[asset.id] ?? 0
                    let excess = max(interim - checkingFloor, 0)
                    guard excess > 0 else { continue }
                    interimBalances[asset.id] = interim - excess
                    totalSwept += excess
                }
                if totalSwept > 0 {
                    interimBalances[sweepDestinationID] = (interimBalances[sweepDestinationID] ?? 0) + totalSwept
                }
            }

            // Check whether currently-locked assets (not-yet-sold real estate, not-yet-60 401k)
            // would have covered the shortfall if they'd been accessible.
            var couldCoverWithLockedRealEstate = false
            var couldCoverWithLockedEarly401k = false
            if unmetShortfall > shortfallTolerance {
                let lockedRealEstateValue = profile.assets
                    .filter { $0.category == .realEstate && !isAvailable($0, at: yearIndex) }
                    .reduce(0.0) { total, asset in
                        let interim = interimBalances[asset.id] ?? 0
                        let equity = max(interim - estimatedMortgageRemaining(for: asset, at: yearIndex), 0)
                        return total + equity
                    }
                let locked401kValue = profile.assets
                    .filter { $0.category == .retirement401k && !isAvailable($0, at: yearIndex) }
                    .reduce(0.0) { $0 + (interimBalances[$1.id] ?? 0) }

                couldCoverWithLockedRealEstate = lockedRealEstateValue >= outstandingShortfall
                couldCoverWithLockedEarly401k = locked401kValue >= outstandingShortfall
            }

            // 5. Finalize balances for the year, build snapshots (equity-aware)
            var assetSnapshots: [AssetYearSnapshot] = []
            var endingTotal: Double = 0
            var totalTaxPaid: Double = incomeTaxThisYear

            for asset in profile.assets {
                let startingBalance = runningBalances[asset.id] ?? 0
                let growth = growthByAsset[asset.id] ?? 0
                let mortgagePayoff = mortgagePayoffByAsset[asset.id] ?? 0
                let contribution = netContributionByAsset[asset.id] ?? 0
                let tax = taxByAsset[asset.id] ?? 0
                var ending = interimBalances[asset.id] ?? 0
                if ending < 0 { ending = 0 }

                let sold = isAvailable(asset, at: yearIndex)
                let lockedYearsRemaining = sold ? 0 : yearsUntilAvailable(for: asset, at: yearIndex)
                let equity: Double
                if asset.category == .realEstate && !sold {
                    equity = max(ending - estimatedMortgageRemaining(for: asset, at: yearIndex), 0)
                } else {
                    equity = ending
                }

                runningBalances[asset.id] = ending
                endingTotal += equity
                totalTaxPaid += tax

                assetSnapshots.append(AssetYearSnapshot(
                    assetID: asset.id,
                    assetName: asset.name,
                    category: asset.category,
                    startingBalance: startingBalance,
                    growth: growth,
                    mortgagePayoff: mortgagePayoff,
                    netContribution: contribution,
                    taxPaid: tax,
                    endingBalance: ending,
                    equity: equity,
                    isAvailable: sold,
                    yearsLockedRemaining: lockedYearsRemaining
                ))
            }

            let investmentGrowthTotal = growthByAsset.values.reduce(0, +)

            yearByYear.append(YearProjection(
                yearIndex: yearIndex,
                startingBalance: startingTotal,
                totalIncome: totalIncome,
                totalSpending: spendingThisYear,
                investmentGrowth: investmentGrowthTotal,
                totalTaxPaid: totalTaxPaid,
                unmetShortfall: unmetShortfall,
                couldCoverWithLockedRealEstate: couldCoverWithLockedRealEstate,
                couldCoverWithLockedEarly401k: couldCoverWithLockedEarly401k,
                endingBalance: endingTotal,
                assetSnapshots: assetSnapshots,
                incomeSnapshots: incomeSnapshots,
                fixedExpenseSnapshots: fixedExpenseSnapshotsThisYear,
                variableSpendingThisYear: variableSpendingThisYearValue,
                outstandingShortfall: outstandingShortfall
            ))
        }

        return assembleResult(yearByYear: yearByYear, totalYears: totalYears, goal: profile.goal)
    }

    /// Turns a completed year-by-year simulation into the summary fields
    /// (shortfall detection, goal-met, status, locked-resource conflicts).
    /// Extracted from the tail of project(...) so a stitched, multi-segment
    /// scenario result can be assembled with the exact same logic — not a
    /// separately maintained copy that could quietly drift from it.
    static func assembleResult(yearByYear: [YearProjection], totalYears: Int, goal: RetirementGoal) -> ProjectionResult {
        let shortfallTolerance: Double = 1.0

        // Two distinct signals:
        // 1. firstShortfallYear — the first year with ANY unmet shortfall, even a
        //    temporary one that later recovers.
        // 2. yearsUntilMoneyRunsOut — the PERMANENT run-out point: only set if the
        //    shortfall streak runs all the way to the final year without recovering.
        var firstShortfallYear: Int? = yearByYear.first(where: { $0.unmetShortfall > shortfallTolerance })?.yearIndex

        var yearsUntilMoneyRunsOut: Int? = nil
        for i in stride(from: yearByYear.count - 1, through: 0, by: -1) {
            let year = yearByYear[i]
            if year.unmetShortfall > shortfallTolerance || year.outstandingShortfall > shortfallTolerance {
                yearsUntilMoneyRunsOut = year.yearIndex
            } else {
                break
            }
        }

        // Exception: for a "spend it all" goal, a shortfall confined SOLELY to the
        // very final modeled year (life expectancy) is the intended outcome of a
        // successful plan — drawing down to ~zero right around then — not a failure.
        // Only suppress it when no earlier year had any shortfall.
        if goal.goalType == .zeroAtDeath,
           firstShortfallYear == totalYears,
           yearsUntilMoneyRunsOut == totalYears {
            firstShortfallYear = nil
            yearsUntilMoneyRunsOut = nil
        }

        let endingBalance = yearByYear.last?.endingBalance ?? 0
        // Bills still unpaid at the end mean the goal isn't met (except the
        // spend-it-all final-year case cleared above).
        let unpaidAtEnd = firstShortfallYear == nil ? 0 : (yearByYear.last?.outstandingShortfall ?? 0)

        let goalMet: Bool
        switch goal.goalType {
        case .zeroAtDeath:
            goalMet = endingBalance >= 0 && unpaidAtEnd <= shortfallTolerance
        case .leaveInheritance:
            goalMet = endingBalance >= goal.inheritanceAmount && unpaidAtEnd <= shortfallTolerance
        }

        let status = calculateStatus(
            yearsUntilMoneyRunsOut: yearsUntilMoneyRunsOut,
            firstShortfallYear: firstShortfallYear,
            totalYears: totalYears,
            endingBalance: endingBalance,
            goal: goal
        )

        // Check whether the very first shortfall year would have been covered by
        // resources that are simply locked (not-yet-sold real estate, or a 401k
        // before age 60) — relevant whether the failure is permanent or temporary.
        var hasLockedResourceConflict = false
        var lockedConflictInvolvesRealEstate = false
        var lockedConflictInvolvesEarly401k = false
        if let shortfallYear = firstShortfallYear, let conflictYear = yearByYear.first(where: { $0.yearIndex == shortfallYear }) {
            if conflictYear.couldCoverWithLockedRealEstate {
                hasLockedResourceConflict = true
                lockedConflictInvolvesRealEstate = true
            }
            if conflictYear.couldCoverWithLockedEarly401k {
                hasLockedResourceConflict = true
                lockedConflictInvolvesEarly401k = true
            }
        }

        return ProjectionResult(
            yearByYear: yearByYear,
            yearsUntilMoneyRunsOut: yearsUntilMoneyRunsOut,
            firstShortfallYear: firstShortfallYear,
            endingBalance: endingBalance,
            goalMet: goalMet,
            status: status,
            hasLockedResourceConflict: hasLockedResourceConflict,
            lockedConflictInvolvesRealEstate: lockedConflictInvolvesRealEstate,
            lockedConflictInvolvesEarly401k: lockedConflictInvolvesEarly401k
        )
    }

    /// Solves for the extra (or reduced) ANNUAL spending that would land the plan
    /// exactly at its goal balance by the end of the plan horizon, with every year along
    /// the way paid for (a temporary gap counts too: money that arrives in 2035 can't pay
    /// for spending more in 2030). Positive = headroom (could spend more), negative =
    /// shortfall (would need to cut). Uses binary search since taxes and withdrawal
    /// ordering make this non-linear.
    ///
    /// Note: "meets the goal" checks for zero shortfall, NOT just a positive
    /// final balance — protected liquidity floors (savings/checking minimums) keep the
    /// final balance pinned above zero even in a scenario with years of real shortfall,
    /// so final-balance-only would badly overstate headroom.
    static func solveMonthlySpendingAdjustment(for profile: FinancialProfile) -> Double {
        let target: Double = profile.goal.goalType == .leaveInheritance ? profile.goal.inheritanceAmount : 0

        // The solver adjusts the VARIABLE portion of spending only — fixed expenses
        // (rent, mortgage, etc.) aren't something a "spend more/less" recommendation
        // can move, so they stay untouched and only the discretionary amount flexes.
        func meetsGoal(forAnnualDelta delta: Double) -> Bool {
            var modified = profile
            modified.spending.variableMonthlySpending = max(profile.spending.variableMonthlySpending + delta / 12, 0)
            let result = project(profile: modified)
            return result.yearsUntilMoneyRunsOut == nil && result.firstShortfallYear == nil && result.endingBalance >= target
        }

        let baseMeets = meetsGoal(forAnnualDelta: 0)

        var lowDelta: Double
        var highDelta: Double

        if baseMeets {
            // Feasible at delta=0 (and below). Find the max delta (headroom) that's
            // still feasible.
            lowDelta = 0
            highDelta = max(profile.totalAssets, profile.spending.currentAnnualSpending, 10_000) * 2 + 50_000
            var expandGuard = 0
            while meetsGoal(forAnnualDelta: highDelta) && expandGuard < 10 {
                highDelta *= 2
                expandGuard += 1
            }
        } else {
            // Infeasible at delta=0. Find the largest (least negative) delta that
            // becomes feasible. Can only cut the variable portion, not fixed expenses.
            lowDelta = -profile.spending.variableMonthlySpending * 12
            highDelta = 0
            // Edge case: infeasible even at zero variable spending (e.g. locked assets
            // can't cover a near-term gap no matter what, or fixed expenses alone
            // exceed what's available). Report the maximum possible cut rather than
            // let the search silently collapse to a meaningless value.
            if !meetsGoal(forAnnualDelta: lowDelta) {
                return lowDelta / 12
            }
        }

        // In both cases, meetsGoal is true at lowDelta and false at highDelta (or
        // becomes false as delta increases) — so the same rule applies: narrow toward
        // the largest delta that's still feasible.
        for _ in 0..<40 {
            let mid = (lowDelta + highDelta) / 2
            if meetsGoal(forAnnualDelta: mid) {
                lowDelta = mid
            } else {
                highDelta = mid
            }
        }

        return lowDelta / 12
    }

    /// Solves for the monthly variable-spending adjustment that closes a
    /// TEMPORARY gap — minimizing the shortfall within a specific window —
    /// rather than solving for "never permanently runs out"
    /// (solveMonthlySpendingAdjustment above). That's the wrong question
    /// for a gap that, by definition, already recovers on its own; this
    /// mirrors the same binary-search structure with a different success
    /// test. Returns a negative number if spending needs to be cut.
    static func solveMonthlySpendingAdjustmentForGap(for profile: FinancialProfile, throughYearIndex: Int) -> Double {
        func windowedShortfallAfterDelta(_ delta: Double) -> Double {
            var modified = profile
            modified.spending.variableMonthlySpending = max(profile.spending.variableMonthlySpending + delta / 12, 0)
            let result = project(profile: modified)
            return result.yearByYear.filter { $0.yearIndex <= throughYearIndex }.reduce(0.0) { $0 + $1.unmetShortfall }
        }

        func gapClosed(forAnnualDelta delta: Double) -> Bool {
            windowedShortfallAfterDelta(delta) < 1
        }

        let baseClosed = gapClosed(forAnnualDelta: 0)

        var lowDelta: Double
        var highDelta: Double

        if baseClosed {
            lowDelta = 0
            highDelta = max(profile.totalAssets, profile.spending.currentAnnualSpending, 10_000) * 2 + 50_000
            var expandGuard = 0
            while gapClosed(forAnnualDelta: highDelta) && expandGuard < 10 {
                highDelta *= 2
                expandGuard += 1
            }
        } else {
            lowDelta = -profile.spending.variableMonthlySpending * 12
            highDelta = 0
            if !gapClosed(forAnnualDelta: lowDelta) {
                return lowDelta / 12
            }
        }

        for _ in 0..<40 {
            let mid = (lowDelta + highDelta) / 2
            if gapClosed(forAnnualDelta: mid) {
                lowDelta = mid
            } else {
                highDelta = mid
            }
        }

        return lowDelta / 12
    }

    /// Solves for the smallest additional ANNUAL income, starting at a given
    /// year, that closes the shortfall within a specific window — mirrors
    /// the spending solver's binary-search approach, but searches upward
    /// from zero since income has no natural upper bound the way spending
    /// has a floor at zero. Always converges on a value that fully closes
    /// the window (unlike spending, more income is never impossible in
    /// principle — just potentially unrealistic, which is a judgment left
    /// to the person reading the number, not something to gate here).
    static func solveAdditionalIncomeForGap(for profile: FinancialProfile, startYearIndex: Int, throughYearIndex: Int) -> Double {
        let referencePerson = profile.household.people.first
        let startAge = (referencePerson?.currentAge ?? profile.household.simulationStartAge) + startYearIndex

        func windowedShortfallWithIncome(_ annualAmount: Double) -> Double {
            var modified = profile
            modified.incomeSources.append(IncomeSource(
                name: "Additional Income",
                annualAmount: annualAmount,
                startAge: startAge,
                endAge: nil
            ))
            let result = project(profile: modified)
            return result.yearByYear.filter { $0.yearIndex <= throughYearIndex }.reduce(0.0) { $0 + $1.unmetShortfall }
        }

        func gapClosed(withAnnualIncome amount: Double) -> Bool {
            windowedShortfallWithIncome(amount) < 1
        }

        guard !gapClosed(withAnnualIncome: 0) else { return 0 }

        var low: Double = 0
        var high: Double = max(profile.spending.currentAnnualSpending, 10_000) * 2 + 50_000
        var expandGuard = 0
        while !gapClosed(withAnnualIncome: high) && expandGuard < 10 {
            high *= 2
            expandGuard += 1
        }

        for _ in 0..<40 {
            let mid = (low + high) / 2
            if gapClosed(withAnnualIncome: mid) {
                high = mid
            } else {
                low = mid
            }
        }

        return high
    }

    /// The earliest age at which the person could stop working while the plan still works — meaning
    /// it survives to the last year AND meets the goal (an inheritance target counts).
    ///
    /// A thin wrapper over the shared scan in RetirementScan.swift, so this and the retirement-age
    /// card can never disagree about what "stop working at X" means. There, work income runs exactly
    /// through the chosen age: capped if entered later, extended if entered earlier. Only the first
    /// person's work income moves; a partner's stays as entered.
    ///
    /// Scans linearly from the current age and stops at the first age that works. (Working longer
    /// almost always helps, so this could be a binary search, but a linear scan is simpler to verify
    /// and the same scan feeds the age ladder.)
    ///
    /// Returns nil if no age works even through life expectancy — the caller should fall back to the
    /// plan's as-entered run-out point rather than force an age onto a situation where none exists.
    static func solveEarliestRetirementAge(for profile: FinancialProfile, oneTimeCashEvents: [Int: Double] = [:]) -> Int? {
        scanRetirementAges(profile: profile, stopAtFirstWorking: true, oneTimeCashEvents: oneTimeCashEvents).earliestWorkingAge
    }

    private static func calculateStatus(
        yearsUntilMoneyRunsOut: Int?,
        firstShortfallYear: Int?,
        totalYears: Int,
        endingBalance: Double,
        goal: RetirementGoal
    ) -> RunwayStatus {
        let targetBalance: Double = goal.goalType == .leaveInheritance ? goal.inheritanceAmount : 0

        if let runOutYear = yearsUntilMoneyRunsOut {
            // Permanent failure — never recovers by the end of the plan.
            let yearsShort = totalYears - runOutYear
            if yearsShort <= 0 {
                return endingBalance >= targetBalance ? .green : .yellow
            } else if yearsShort <= 3 {
                return .yellow
            } else {
                return .red
            }
        }

        if firstShortfallYear != nil {
            // Recovers long-term, but there's a real near-term gap to address.
            return .warning
        }

        return endingBalance >= targetBalance ? .green : .yellow
    }
}
