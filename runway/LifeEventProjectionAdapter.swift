import Foundation

/// Converts a set of hypothetical life events into engine-applicable
/// changes. Two different mechanisms, matched to what each kind of impact
/// actually needs:
///
/// - Ongoing impacts (fixed cost/variable spending/income) become a
///   synthetic IncomeSource (net positive impact) or FixedExpense (net
///   negative impact) added to a COPY of the profile — the same approach
///   LifeScenario already uses for ongoing changes, so no new engine
///   mechanism is needed for this part. The three separate levers are
///   collapsed into one net monthly figure rather than kept separate —
///   simpler and safer for a hypothetical what-if tool, at the cost of
///   losing a small amount of tax-category nuance between income and
///   spending (they're taxed slightly differently in the real engine).
///
/// - One-time impacts have no existing profile-level mechanism to
///   piggyback on (nothing else represents "a lump sum at year X"), so
///   they're collected into a year-indexed map for ProjectionEngine's own
///   oneTimeCashEvents parameter instead.
nonisolated enum LifeEventProjectionAdapter {
    struct Applied {
        let profile: FinancialProfile
        let oneTimeCashEvents: [Int: Double]
    }

    static func apply(events: [LifeEvent], to profile: FinancialProfile, currentYear: Int) -> Applied {
        var modifiedProfile = profile
        var oneTimeCashEvents: [Int: Double] = [:]
        let referenceAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge

        for event in events {
            let yearIndex = event.calendarYear - currentYear

            if event.oneTimeImpact != 0 {
                oneTimeCashEvents[yearIndex, default: 0] += event.oneTimeImpact
            }

            let netMonthlyImpact = event.monthlyIncomeChange - event.monthlyFixedCostChange - event.monthlyVariableSpendingChange
            guard netMonthlyImpact != 0 else { continue }

            let startAge = referenceAge + yearIndex
            let endAge: Int? = event.durationYears.map { startAge + $0 }

            if netMonthlyImpact > 0 {
                modifiedProfile.incomeSources.append(IncomeSource(
                    name: event.name,
                    annualAmount: netMonthlyImpact * 12,
                    startAge: startAge,
                    endAge: endAge,
                    incomeType: .general,
                    // Life-event income is a modeling convenience, not real
                    // work income — it should never be capped by the
                    // retirement-age solver's own income-stopping logic.
                    continuesAfterRetirement: true
                ))
            } else {
                modifiedProfile.spending.fixedExpenses.append(FixedExpense(
                    name: event.name,
                    monthlyAmount: abs(netMonthlyImpact),
                    startAge: startAge,
                    endAge: endAge
                ))
            }
        }

        return Applied(profile: modifiedProfile, oneTimeCashEvents: oneTimeCashEvents)
    }
}

/// The full result of recalculating a plan with its placed life events
/// applied — the updated projection itself, plus the retirement-age
/// answer computed against that same, life-event-modified profile (so the
/// timeline's "actually possible" marker reflects the events, not the
/// person's unmodified plan).
nonisolated struct LifeEventsPlanSummary {
    let result: ProjectionResult
    let retirementSummary: RetirementAgeSummary
}

nonisolated enum LifeEventsProjectionCalculator {
    static func summarize(baseProfile: FinancialProfile, currentYear: Int) -> LifeEventsPlanSummary {
        let applied = LifeEventProjectionAdapter.apply(events: baseProfile.lifeEventsPlan.events, to: baseProfile, currentYear: currentYear)
        let result = ProjectionEngine.project(profile: applied.profile, oneTimeCashEvents: applied.oneTimeCashEvents)
        let retirementSummary = RetirementAgeCalculator.summarize(profile: applied.profile, result: result, currentYear: currentYear, oneTimeCashEvents: applied.oneTimeCashEvents)
        return LifeEventsPlanSummary(result: result, retirementSummary: retirementSummary)
    }
}
