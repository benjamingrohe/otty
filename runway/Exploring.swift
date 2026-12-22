import Foundation

/// A what-if someone is weighing, shown on Home as a difference from the plan. Never a second verdict.
nonisolated struct ExploringItem: Identifiable, Equatable {
    let id: UUID
    let name: String
    /// "From 2028", "2028–2030" or "Only in 2028".
    let when: String
    /// "$80k more left at 85", "Money would run out at 81", "About the same as your plan".
    let difference: String
    /// True when the what-if leaves them worse off than the plan.
    let isWorse: Bool
}

nonisolated enum ExploringCalculator {
    /// The most recent saved what-ifs, each compared with the plan. Pass the plan Home
    /// describes (`ProfileViewModel.planProfile`), so both sides stop working at the same age.
    static func summarize(profile: FinancialProfile, endAge: Int, limit: Int = 2) -> [ExploringItem] {
        let scenarios = profile.savedLifeScenarios.sorted { $0.createdDate > $1.createdDate }.prefix(limit)
        guard !scenarios.isEmpty else { return [] }

        let base = ProjectionEngine.project(profile: profile)
        let currentAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge

        return scenarios.map { scenario in
            let run = ScenarioRunner.run(profile: profile, scenario: scenario).projectionResult
            let (difference, isWorse) = compare(base: base, scenario: run, currentAge: currentAge, endAge: endAge)
            let when: String
            if let end = scenario.endYear, end > scenario.startYear {
                when = "\(String(scenario.startYear))–\(String(end))"
            } else if scenario.endYear != nil {
                when = "Only in \(String(scenario.startYear))"
            } else {
                when = "From \(String(scenario.startYear))"
            }
            return ExploringItem(id: scenario.id, name: scenario.name, when: when, difference: difference, isWorse: isWorse)
        }
    }

    static func compare(base: ProjectionResult, scenario: ProjectionResult, currentAge: Int, endAge: Int) -> (String, Bool) {
        let baseRunOut = base.yearsUntilMoneyRunsOut.map { currentAge + $0 }
        let scenarioRunOut = scenario.yearsUntilMoneyRunsOut.map { currentAge + $0 }

        switch (baseRunOut, scenarioRunOut) {
        case (nil, let out?):
            return ("Money would run out at \(out)", true)
        case (let planOut?, nil):
            return ("Money would last past \(endAge), not just to \(planOut)", false)
        case (let planOut?, let out?):
            if out == planOut { return ("Runs out at \(out), same as your plan", false) }
            return out > planOut
                ? ("Lasts to \(out) instead of \(planOut)", false)
                : ("Runs out at \(out) instead of \(planOut)", true)
        case (nil, nil):
            let diff = scenario.endingBalance - base.endingBalance
            let noise = max(10_000, abs(base.endingBalance) * 0.02)
            if abs(diff) < noise { return ("About the same as your plan", false) }
            let amount = PlanStateCalculator.compactMoney(abs(diff))
            return diff > 0
                ? ("\(amount) more left at \(endAge)", false)
                : ("\(amount) less left at \(endAge)", true)
        }
    }
}
