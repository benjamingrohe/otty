import Foundation

/// Runs a LifeScenario by chaining the REAL, unmodified ProjectionEngine
/// across up to three segments — before the scenario starts, during it, and
/// after it ends (if it has an end year) — rather than teaching the engine
/// itself to understand time-scheduled changes. Each segment is seeded from
/// the previous one's ending balances and ages, using exactly the mechanism
/// the engine already supports (asset.balance and person.currentAge as the
/// starting point for any run). The engine never needs to know scenarios
/// exist at all, so it can't drift from the single, shared source of truth
/// used for the real plan and What-If Explorer alike.
nonisolated struct ScenarioRunner {
    struct Result {
        var yearByYear: [YearProjection]
        var projectionResult: ProjectionResult
    }

    static func run(profile: FinancialProfile, scenario: LifeScenario) -> Result {
        let currentCalendarYear = Calendar.current.component(.year, from: Date())
        let startOffset = max(scenario.startYear - currentCalendarYear, 0)

        // Segment 1: the real, unmodified plan, exactly as it exists today.
        let baseline = ProjectionEngine.project(profile: profile)

        let hasAnyChange = scenario.newMonthlyVariableSpending != nil
            || !scenario.newIncomeSources.isEmpty
            || !scenario.removedFixedExpenseIDs.isEmpty
            || !scenario.fixedExpenseOverrides.isEmpty
            || !scenario.removedIncomeSourceIDs.isEmpty
            || !scenario.incomeSourceOverrides.isEmpty
        guard hasAnyChange, startOffset < baseline.yearByYear.count,
              let seedYear = baseline.yearByYear.first(where: { $0.yearIndex == startOffset }) else {
            // Nothing to apply, or the scenario starts beyond the modeled
            // horizon entirely — the baseline plan IS the answer.
            return Result(yearByYear: baseline.yearByYear, projectionResult: baseline)
        }

        let preScenarioYears = baseline.yearByYear.filter { $0.yearIndex < startOffset }

        // Segment 2 ("during"): seed balances and ages from where segment 1
        // left off, apply the scenario's changes, then run the same engine
        // fresh — its own yearIndex starts at 0 again here, representing the
        // scenario's first year.
        var duringProfile = seeded(profile, from: seedYear, elapsedYears: startOffset)
        applyScenarioChanges(to: &duringProfile, scenario: scenario, elapsedYears: startOffset)

        let duringStartYear = currentCalendarYear + startOffset
        let duringResult = ProjectionEngine.project(profile: duringProfile, simulationStartYear: duringStartYear, inflationYearsAlreadyApplied: startOffset)

        let scenarioDuration = scenario.endYear.map { max($0 - scenario.startYear, 0) }

        var duringYears: [YearProjection]
        var afterYears: [YearProjection] = []

        if let duration = scenarioDuration, duration < duringResult.yearByYear.count {
            duringYears = duringResult.yearByYear
                .filter { $0.yearIndex < duration }
                .map { offsetYear($0, by: startOffset) }

            // Segment 3 ("after"): scenario has ended — revert to the
            // ORIGINAL profile's spending/income (not duringProfile's),
            // seeded from segment 2's ending balances and ages.
            if let endSeedYear = duringResult.yearByYear.first(where: { $0.yearIndex == duration }) {
                let afterProfile = seeded(profile, from: endSeedYear, elapsedYears: startOffset + duration)
                let afterStartYear = currentCalendarYear + startOffset + duration
                let afterResult = ProjectionEngine.project(profile: afterProfile, simulationStartYear: afterStartYear, inflationYearsAlreadyApplied: startOffset + duration)
                afterYears = afterResult.yearByYear.map { offsetYear($0, by: startOffset + duration) }
            }
        } else {
            // No end date (or it falls beyond this segment's own horizon
            // anyway) — the "during" segment runs all the way out.
            duringYears = duringResult.yearByYear.map { offsetYear($0, by: startOffset) }
        }

        let combined = preScenarioYears + duringYears + afterYears
        let totalYears = profile.household.totalPlanYears
        let assembled = ProjectionEngine.assembleResult(yearByYear: combined, totalYears: totalYears, goal: profile.goal)

        return Result(yearByYear: combined, projectionResult: assembled)
    }

    /// Applies every change a scenario can make to a profile: turning off or
    /// overriding specific existing fixed expenses and income sources,
    /// replacing the variable spending baseline, and adding any brand new
    /// income streams. All in-place on the passed-in profile, which the
    /// caller has already seeded with the right starting balances and ages.
    /// The scenario's amounts are in today's money; `elapsedYears` brings them up to the segment's start,
    /// the same as `seeded` does for the plan's own amounts.
    private static func applyScenarioChanges(to profile: inout FinancialProfile, scenario: LifeScenario, elapsedYears: Int) {
        let inflationFactor = pow(1 + profile.spending.annualInflationRate, Double(elapsedYears))
        profile.spending.fixedExpenses.removeAll { scenario.removedFixedExpenseIDs.contains($0.id) }
        for idx in profile.spending.fixedExpenses.indices {
            if let override = scenario.fixedExpenseOverrides[profile.spending.fixedExpenses[idx].id] {
                profile.spending.fixedExpenses[idx].monthlyAmount = profile.spending.fixedExpenses[idx].inflatesOverTime ? override * inflationFactor : override
            }
        }

        profile.incomeSources.removeAll { scenario.removedIncomeSourceIDs.contains($0.id) }
        for idx in profile.incomeSources.indices {
            if let override = scenario.incomeSourceOverrides[profile.incomeSources[idx].id] {
                profile.incomeSources[idx].annualAmount = override * inflationFactor
            }
        }

        if let newSpending = scenario.newMonthlyVariableSpending {
            profile.spending.variableMonthlySpending = newSpending * inflationFactor
        }

        for newSource in scenario.newIncomeSources {
            profile.incomeSources.append(IncomeSource(
                name: newSource.label,
                annualAmount: newSource.annualAmount * inflationFactor,
                startAge: profile.household.people.first?.currentAge ?? 0,
                endAge: nil,
                incomeType: .general
            ))
        }
    }

    /// Builds a copy of the ORIGINAL profile (correct, unmodified
    /// spending/income) with asset balances and ages advanced to match a
    /// prior segment's ending state — the seed for the next segment to run
    /// from. Deliberately based on the original profile, not whichever
    /// profile the previous segment used, so reverting after a scenario ends
    /// doesn't accidentally carry its changes forward.
    ///
    /// Also pre-inflates spending to account for the elapsed time — every
    /// fresh engine run restarts its OWN inflation compounding at its own
    /// yearIndex 0 (see ProjectionEngine's inflationFactor), so without this,
    /// a later segment would incorrectly restart spending at today's raw,
    /// un-inflated baseline instead of what it should actually be at that
    /// point in time. Uses the exact same formula the engine itself applies
    /// internally, so this can't drift from it.
    private static func seeded(_ original: FinancialProfile, from year: YearProjection, elapsedYears: Int) -> FinancialProfile {
        var result = original
        for snapshot in year.assetSnapshots {
            if let idx = result.assets.firstIndex(where: { $0.id == snapshot.assetID }) {
                result.assets[idx].balance = snapshot.endingBalance
            }
        }
        for idx in result.household.people.indices {
            result.household.people[idx].currentAge += elapsedYears
        }

        let inflationFactor = pow(1 + result.spending.annualInflationRate, Double(elapsedYears))
        result.spending.variableMonthlySpending *= inflationFactor
        // Income grows with prices too (see ProjectionEngine), so it is brought forward the same way.
        for idx in result.incomeSources.indices {
            result.incomeSources[idx].annualAmount *= inflationFactor
        }
        for idx in result.spending.fixedExpenses.indices {
            if result.spending.fixedExpenses[idx].inflatesOverTime {
                result.spending.fixedExpenses[idx].monthlyAmount *= inflationFactor
            }
        }

        return result
    }

    private static func offsetYear(_ year: YearProjection, by offset: Int) -> YearProjection {
        var copy = year
        copy.yearIndex += offset
        return copy
    }
}
