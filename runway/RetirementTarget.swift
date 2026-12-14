import Foundation

// MARK: - "Will I be OK at <age>?"
//
// For someone who named an age, the Home card answers that question directly instead of showing
// the earliest possible age. Everything here is measured in years against their target, the same
// unit they think in.

nonisolated struct RetirementTargetSummary: Equatable {
    enum State: Equatable {
        /// The target works, and an earlier age works too.
        case ahead
        /// The target works and nothing earlier does — or it works with less than a year of spending to spare.
        case onTarget
        /// The target fails, but a later age works.
        case behind
        /// No age works with the plan as it stands.
        case notReachable
    }

    let state: State
    let currentAge: Int
    let targetAge: Int
    let targetCalendarYear: Int
    /// The earliest age that works: before the target when ahead, the target when on target, after it when behind.
    let supportedAge: Int?
    /// Years of spending left over at the end of the plan when stopping at the target (nil if it doesn't work).
    let cushionYears: Double?
    /// The target works, but with less than a year of spending to spare.
    let isThinMargin: Bool
    /// What happens if they stop at the target and it doesn't hold.
    let runOutAgeAtTarget: Int?
    let firstShortfallAgeAtTarget: Int?
    let lifeExpectancyAge: Int
    /// A gap before the target, while still working — there whatever age they stop at.
    let earlierGapAge: Int?

    // Levers: what would make the target work (only worked out when it doesn't).
    /// Spending cut per month that makes the target work, rounded up to $10. nil = none, or not needed.
    let monthlySpendingCut: Double?
    /// Extra pay per year, from now until the target, that makes it work, rounded up to $500.
    let extraAnnualIncome: Double?

    /// Stress check (only worked out when the target works): does it still work if every asset
    /// grows `stressPoints` percentage points slower?
    let holdsWithLowerReturns: Bool?

    /// Positive = years of slack (ahead); negative = years short (behind); 0 = on target.
    var gapYears: Int {
        guard let supportedAge else { return 0 }
        return targetAge - supportedAge
    }

    /// Less than this much spending left at the end of the plan counts as a thin margin.
    static let thinMarginYears = 1.0
    /// How much slower assets grow in the stress check.
    static let stressPoints = 2.0

    var hasLevers: Bool { monthlySpendingCut != nil || extraAnnualIncome != nil }
}

nonisolated enum RetirementTargetCalculator {
    /// nil unless the person has said they want to stop at a specific age.
    static func summarize(
        profile: FinancialProfile,
        currentYear: Int,
        oneTimeCashEvents: [Int: Double] = [:]
    ) -> RetirementTargetSummary? {
        guard let stated = profile.goal.statedTargetAge else { return nil }

        let range = profile.household.retirementAgeRange
        let target = min(max(stated, range.lowerBound), range.upperBound)
        let currentAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge
        let lifeExpectancy = profile.household.people.first?.lifeExpectancy ?? 85

        let atTarget = ProjectionEngine.evaluateRetirement(profile: profile, at: target, oneTimeCashEvents: oneTimeCashEvents)

        func make(
            _ state: RetirementTargetSummary.State,
            supported: Int?,
            thin: Bool,
            levers: (spending: Double?, income: Double?) = (nil, nil),
            holdsWithLowerReturns: Bool? = nil
        ) -> RetirementTargetSummary {
            RetirementTargetSummary(
                state: state,
                currentAge: currentAge,
                targetAge: target,
                targetCalendarYear: currentYear + max(target - currentAge, 0),
                supportedAge: supported,
                cushionYears: atTarget.works ? atTarget.cushionYears : nil,
                isThinMargin: thin,
                runOutAgeAtTarget: atTarget.works ? nil : atTarget.runOutAge,
                firstShortfallAgeAtTarget: atTarget.works ? nil : atTarget.firstShortfallAge,
                lifeExpectancyAge: lifeExpectancy,
                earlierGapAge: atTarget.earlierGapAge,
                monthlySpendingCut: levers.spending,
                extraAnnualIncome: levers.income,
                holdsWithLowerReturns: holdsWithLowerReturns
            )
        }

        if atTarget.works {
            let thin = (atTarget.cushionYears ?? .infinity) < RetirementTargetSummary.thinMarginYears
            // Only look below the target when there's room below it.
            var earliest = target
            if target > currentAge {
                let below = ProjectionEngine.scanRetirementAges(
                    profile: profile,
                    ages: currentAge...(target - 1),
                    stopAtFirstWorking: true,
                    oneTimeCashEvents: oneTimeCashEvents
                )
                if let found = below.earliestWorkingAge { earliest = found }
            }
            let holds = holdsWithLowerReturns(profile: profile, target: target, oneTimeCashEvents: oneTimeCashEvents)
            if earliest < target && !thin {
                return make(.ahead, supported: earliest, thin: false, holdsWithLowerReturns: holds)
            }
            return make(.onTarget, supported: earliest, thin: thin, holdsWithLowerReturns: holds)
        }

        // The target fails: how much later does it take?
        if target < lifeExpectancy {
            let above = ProjectionEngine.scanRetirementAges(
                profile: profile,
                ages: (target + 1)...lifeExpectancy,
                stopAtFirstWorking: true,
                oneTimeCashEvents: oneTimeCashEvents
            )
            if let found = above.earliestWorkingAge {
                return make(.behind, supported: found, thin: false, levers: levers(profile: profile, target: target, currentAge: currentAge, oneTimeCashEvents: oneTimeCashEvents))
            }
        }
        return make(.notReachable, supported: nil, thin: false, levers: levers(profile: profile, target: target, currentAge: currentAge, oneTimeCashEvents: oneTimeCashEvents))
    }

    // MARK: - Stress check

    /// Does stopping at `target` still work if every asset grows 2 points slower than assumed?
    static func holdsWithLowerReturns(profile: FinancialProfile, target: Int, oneTimeCashEvents: [Int: Double]) -> Bool {
        var stressed = profile
        for i in stressed.assets.indices {
            stressed.assets[i].annualGrowthRate = max(stressed.assets[i].annualGrowthRate - RetirementTargetSummary.stressPoints / 100, 0)
        }
        return ProjectionEngine.evaluateRetirement(profile: stressed, at: target, oneTimeCashEvents: oneTimeCashEvents).works
    }

    // MARK: - Levers

    private static func levers(
        profile: FinancialProfile,
        target: Int,
        currentAge: Int,
        oneTimeCashEvents: [Int: Double]
    ) -> (spending: Double?, income: Double?) {
        func works(_ p: FinancialProfile) -> Bool {
            ProjectionEngine.evaluateRetirement(profile: p, at: target, oneTimeCashEvents: oneTimeCashEvents).works
        }
        return (
            spendingCut(profile: profile, works: works),
            target > currentAge ? extraIncome(profile: profile, currentAge: currentAge, target: target, works: works) : nil
        )
    }

    /// Smallest monthly cut to flexible spending that makes the target work, rounded up to $10.
    /// nil if even spending nothing flexible isn't enough.
    private static func spendingCut(profile: FinancialProfile, works: (FinancialProfile) -> Bool) -> Double? {
        let flexible = profile.spending.variableMonthlySpending
        guard flexible > 0 else { return nil }

        func cut(_ monthly: Double) -> FinancialProfile {
            var p = profile
            p.spending.variableMonthlySpending = max(flexible - monthly, 0)
            return p
        }
        guard works(cut(flexible)) else { return nil }

        var low = 0.0, high = flexible          // fails at low, works at high
        for _ in 0..<24 {
            let mid = (low + high) / 2
            if works(cut(mid)) { high = mid } else { low = mid }
        }
        var rounded = (high / 10).rounded(.up) * 10
        while rounded < flexible && !works(cut(rounded)) { rounded += 10 }
        return min(rounded, flexible)
    }

    /// Smallest extra yearly pay, from today until the target, that makes the target work, rounded up
    /// to $500. nil if even a very large amount isn't enough (something other than income is the limit).
    private static func extraIncome(profile: FinancialProfile, currentAge: Int, target: Int, works: (FinancialProfile) -> Bool) -> Double? {
        let ownerID = profile.household.people.first?.id

        func extra(_ amount: Double) -> FinancialProfile {
            var p = profile
            p.incomeSources.append(IncomeSource(
                name: "Extra income",
                annualAmount: amount,
                ownerID: ownerID,
                startAge: currentAge,
                endAge: target
            ))
            return p
        }

        var high = max(profile.spending.currentAnnualSpending * 2, 50_000)
        var guardCount = 0
        while !works(extra(high)) && guardCount < 3 {
            high *= 2
            guardCount += 1
        }
        guard works(extra(high)) else { return nil }

        var low = 0.0                            // fails at low (the target doesn't work as entered)
        for _ in 0..<22 {
            let mid = (low + high) / 2
            if works(extra(mid)) { high = mid } else { low = mid }
        }
        var rounded = (high / 500).rounded(.up) * 500
        while !works(extra(rounded)) { rounded += 500 }
        return rounded
    }
}
