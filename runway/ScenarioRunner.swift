import Foundation

/// Runs a LifeScenario: the real plan, with the scenario's income and spending changes in the years
/// it covers. It is the same single run of the same engine as the plan itself, so nothing can get
/// lost or counted twice where the scenario starts and ends.
nonisolated struct ScenarioRunner {
    struct Result {
        var yearByYear: [YearProjection]
        var projectionResult: ProjectionResult
    }

    static func run(profile: FinancialProfile, scenario: LifeScenario) -> Result {
        let result = ProjectionEngine.project(profile: profile, scenario: scenario)
        return Result(yearByYear: result.yearByYear, projectionResult: result)
    }
}

nonisolated extension LifeScenario {
    /// The plan as it looks while this scenario runs: specific fixed expenses and income sources
    /// turned off or changed, a new amount for variable spending, and any brand new income. All
    /// amounts are in today's money, like the plan's own.
    func applied(to original: FinancialProfile) -> FinancialProfile {
        var profile = original

        profile.spending.fixedExpenses.removeAll { removedFixedExpenseIDs.contains($0.id) }
        for i in profile.spending.fixedExpenses.indices {
            if let amount = fixedExpenseOverrides[profile.spending.fixedExpenses[i].id] {
                profile.spending.fixedExpenses[i].monthlyAmount = amount
            }
        }

        profile.incomeSources.removeAll { removedIncomeSourceIDs.contains($0.id) }
        for i in profile.incomeSources.indices {
            if let amount = incomeSourceOverrides[profile.incomeSources[i].id] {
                profile.incomeSources[i].annualAmount = amount
            }
        }

        if let newMonthlyVariableSpending {
            profile.spending.variableMonthlySpending = newMonthlyVariableSpending
        }

        for source in newIncomeSources {
            profile.incomeSources.append(IncomeSource(
                id: source.id,
                name: source.label,
                annualAmount: source.annualAmount,
                // Active for as long as the scenario is.
                startAge: 0,
                endAge: nil,
                incomeType: .general,
                continuesAfterRetirement: true
            ))
        }
        return profile
    }
}
