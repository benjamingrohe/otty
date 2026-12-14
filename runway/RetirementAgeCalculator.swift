import Foundation

/// Everything the retirement-age status card needs to render — either the
/// solved retirement age with its supporting figures, or (when no age
/// works even through life expectancy) a fallback to the plan's actual,
/// as-entered run-out point. The card should never force an age onto a
/// situation where none exists.
nonisolated struct RetirementAgeSummary {
    /// nil only when no viable age was found — check this first.
    let retirementAge: Int?
    let currentAge: Int
    let retirementCalendarYear: Int
    let yearsUntilRetirement: Int
    /// True when the solved age is at or before the person's current age
    /// — the "you could retire today" case.
    let canRetireToday: Bool
    let startingBalanceAtRetirement: Double
    let lifeExpectancyAge: Int
    let balanceAtLifeExpectancy: Double

    // Fallback fields — only meaningful when retirementAge is nil.
    let runOutAge: Int?
    let runOutCalendarYear: Int?
    let yearsShortOfGoal: Int?

    /// The full year-by-year data from the "retire at this age" test
    /// projection — exposed specifically so a debug view can inspect
    /// unmetShortfall directly and confirm a low balance figure is
    /// genuine, not a floored value masking a real deficit. Empty when
    /// retirementAge is nil (the fallback case has no such test to show).
    let testYearByYear: [YearProjection]

    /// Only set in the fallback case when the plan doesn't run out for good but has a gap along the
    /// way (money short in some years, recovering later): the age the gap starts.
    var gapStartAge: Int? = nil
}

nonisolated enum RetirementAgeCalculator {
    static func summarize(profile: FinancialProfile, result: ProjectionResult, currentYear: Int, oneTimeCashEvents: [Int: Double] = [:]) -> RetirementAgeSummary {
        let currentAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge
        let lifeExpectancy = profile.household.people.first?.lifeExpectancy ?? 85

        guard let retirementAge = ProjectionEngine.solveEarliestRetirementAge(for: profile, oneTimeCashEvents: oneTimeCashEvents) else {
            // No viable age at all — fall back to the person's CURRENT,
            // as-entered plan's actual run-out point, not a modified test.
            let runOutYearIndex = result.yearsUntilMoneyRunsOut
            return RetirementAgeSummary(
                retirementAge: nil,
                currentAge: currentAge,
                retirementCalendarYear: currentYear,
                yearsUntilRetirement: 0,
                canRetireToday: false,
                startingBalanceAtRetirement: 0,
                lifeExpectancyAge: lifeExpectancy,
                balanceAtLifeExpectancy: 0,
                runOutAge: runOutYearIndex.map { currentAge + $0 },
                runOutCalendarYear: runOutYearIndex.map { currentYear + $0 },
                yearsShortOfGoal: runOutYearIndex.map { max(lifeExpectancy - (currentAge + $0), 0) },
                testYearByYear: [],
                gapStartAge: runOutYearIndex == nil ? result.firstShortfallYear.map { currentAge + $0 } : nil
            )
        }

        // Re-run the winning scenario (same income-capping logic the
        // solver itself used) to get real balance figures at both the
        // retirement point and life expectancy — the solver only returns
        // the age, not the full projection. oneTimeCashEvents is passed
        // through here too: without it, a life event's one-time impact
        // (an inheritance, a home sale) would correctly show up in the
        // main recalculated result but silently NOT show up in this
        // card's own balance figures, since this is an entirely separate
        // projection run.
        // Same transformation the solver itself used (shared, so the card's balances always describe
        // exactly the scenario the age was solved for).
        let testProfile = ProjectionEngine.profile(profile, retiringAt: retirementAge)
        let testResult = ProjectionEngine.project(profile: testProfile, oneTimeCashEvents: oneTimeCashEvents)

        let retirementYearIndex = retirementAge - currentAge
        let lifeExpectancyYearIndex = lifeExpectancy - currentAge

        let startingBalance = testResult.yearByYear.first(where: { $0.yearIndex == retirementYearIndex })?.endingBalance ?? testResult.endingBalance
        let balanceAtLifeExpectancy = testResult.yearByYear.first(where: { $0.yearIndex == lifeExpectancyYearIndex })?.endingBalance ?? testResult.endingBalance

        return RetirementAgeSummary(
            retirementAge: retirementAge,
            currentAge: currentAge,
            retirementCalendarYear: currentYear + retirementYearIndex,
            yearsUntilRetirement: retirementYearIndex,
            canRetireToday: retirementAge <= currentAge,
            startingBalanceAtRetirement: startingBalance,
            lifeExpectancyAge: lifeExpectancy,
            balanceAtLifeExpectancy: balanceAtLifeExpectancy,
            runOutAge: nil,
            runOutCalendarYear: nil,
            yearsShortOfGoal: nil,
            testYearByYear: testResult.yearByYear
        )
    }
}
