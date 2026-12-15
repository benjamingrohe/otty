import Foundation

// MARK: - "How does my plan look at different ages?"
//
// For people who haven't picked an age ("Not sure yet"), a short ladder of ages shows where the plan
// works and where it doesn't. For "As soon as I can", the earliest rung also says how comfortable it is.

nonisolated struct RetirementLadder: Equatable {
    enum Verdict: Equatable {
        case works          // works with at least a year of spending to spare
        case thin           // works, but with less than a year of spending to spare
        case fails          // doesn't work
    }

    struct Rung: Equatable, Identifiable {
        var id: Int { age }
        let age: Int
        let verdict: Verdict
        let cushionYears: Double?
        let runOutAge: Int?
        let firstShortfallAge: Int?
        /// The earliest age that works — marked on the ladder.
        let isEarliest: Bool
        var earlierGapAge: Int? = nil
        /// The age they set as their target.
        var isTarget: Bool = false
        /// What's left at the end of the plan when stopping at this age.
        var leftAtEnd: Double = 0
    }

    let rungs: [Rung]
    let currentAge: Int
    /// A gap while still working that shows up whatever age they stop at (the earliest one found).
    let earlierGapAge: Int?

    var earliest: Rung? { rungs.first { $0.isEarliest } }
}

nonisolated enum RetirementLadderCalculator {
    /// Everyday retirement ages, plus the earliest age that works (if there is one).
    private static let milestoneAges = [55, 60, 62, 65, 67, 70, 75]
    private static let maxRungs = 6

    static func build(
        profile: FinancialProfile,
        earliestAge: Int?,
        targetAge: Int? = nil,
        oneTimeCashEvents: [Int: Double] = [:]
    ) -> RetirementLadder? {
        let range = profile.household.retirementAgeRange
        let currentAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge

        var ages = Set(milestoneAges.filter { range.contains($0) })
        if let earliestAge, range.contains(earliestAge) { ages.insert(earliestAge) }
        if let targetAge, range.contains(targetAge) { ages.insert(targetAge) }
        guard !ages.isEmpty else { return nil }

        var sorted = ages.sorted()
        // Too many rungs reads as a table, not a glance. Keep the earliest and the ones nearest it.
        if sorted.count > maxRungs {
            let anchor = targetAge ?? earliestAge ?? sorted[0]
            sorted = Array(sorted.sorted { abs($0 - anchor) < abs($1 - anchor) }.prefix(maxRungs)).sorted()
        }

        let rungs = sorted.map { age -> RetirementLadder.Rung in
            let outcome = ProjectionEngine.evaluateRetirement(profile: profile, at: age, oneTimeCashEvents: oneTimeCashEvents)
            let verdict: RetirementLadder.Verdict
            if !outcome.works {
                verdict = .fails
            } else if (outcome.cushionYears ?? .infinity) < RetirementTargetSummary.thinMarginYears {
                verdict = .thin
            } else {
                verdict = .works
            }
            return RetirementLadder.Rung(
                age: age,
                verdict: verdict,
                cushionYears: outcome.works ? outcome.cushionYears : nil,
                runOutAge: outcome.works ? nil : outcome.runOutAge,
                firstShortfallAge: outcome.works ? nil : outcome.firstShortfallAge,
                isEarliest: age == earliestAge,
                earlierGapAge: outcome.earlierGapAge,
                isTarget: age == targetAge,
                leftAtEnd: outcome.endingBalance
            )
        }
        let earlierGap = rungs.compactMap { $0.earlierGapAge }.min()
        return RetirementLadder(rungs: rungs, currentAge: currentAge, earlierGapAge: earlierGap)
    }
}
