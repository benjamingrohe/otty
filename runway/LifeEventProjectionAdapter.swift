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
            // The engine counts the end age itself, so 4 years from age 50 run through 53.
            let endAge: Int? = event.durationYears.map { startAge + max($0, 1) - 1 }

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

    /// The events the person marked "I expect this", applied to the profile so
    /// every projection of the real plan includes them. Returns nil when there
    /// are none. The planned events are removed from the returned profile so
    /// they are never applied twice.
    ///
    /// - A home sale tied to a property sets that property's sale year
    ///   (the engine already knows how to sell it, pay the mortgage and tax),
    ///   instead of dropping the equity in as loose cash.
    static func planned(_ profile: FinancialProfile, currentYear: Int) -> Applied? {
        let planned = profile.lifeEventsPlan.events.filter { $0.inPlan }
        guard !planned.isEmpty else { return nil }
        var base = profile
        base.lifeEventsPlan.events.removeAll { $0.inPlan }

        var events: [LifeEvent] = []
        for original in planned {
            var event = original
            if event.templateType == .sellRealEstate,
               let assetID = event.relatedAssetID,
               let index = base.assets.firstIndex(where: { $0.id == assetID }) {
                base.assets[index].plannedSaleYear = event.calendarYear
                event.oneTimeImpact = 0
            }
            events.append(event)
        }

        let applied = apply(events: events, to: base, currentYear: currentYear)
        // A one-time amount from a year that is already behind us has happened.
        let cash = applied.oneTimeCashEvents.filter { $0.key >= 0 }
        return Applied(profile: applied.profile, oneTimeCashEvents: cash)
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
        // Planned events are already part of every projection (ProjectionEngine
        // applies them); only the "just exploring" ones are added here.
        let exploring = baseProfile.lifeEventsPlan.events.filter { !$0.inPlan }
        let applied = LifeEventProjectionAdapter.apply(events: exploring, to: baseProfile, currentYear: currentYear)
        let result = ProjectionEngine.project(profile: applied.profile, oneTimeCashEvents: applied.oneTimeCashEvents)
        let retirementSummary = RetirementAgeCalculator.summarize(profile: applied.profile, result: result, currentYear: currentYear, oneTimeCashEvents: applied.oneTimeCashEvents)
        return LifeEventsPlanSummary(result: result, retirementSummary: retirementSummary)
    }
}
