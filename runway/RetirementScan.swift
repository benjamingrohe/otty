import Foundation

// MARK: - Retirement age scan
//
// "If I stop working at age X, does the plan work?" — asked for every X in a range, from ONE shared
// definition of what "stop working at X" and "works" mean. Everything that talks about retirement
// ages (the earliest-age solver, the retirement-age card, and soon the target-vs-plan card and the
// age ladder) reads from here, so they can never disagree with each other.
//
// Two definitions matter, and both are deliberate:
//
// 1. "Stop working at X" means work income runs EXACTLY through age X — it is capped if the person
//    entered a later end age, and EXTENDED if they entered an earlier one (or none was reachable).
//    The previous solver could only cap, so it could answer "how soon?" but never "what about 67?"
//    when the plan as entered stopped earlier. Extending assumes the salary simply continues
//    unchanged, which is the simplest honest assumption and is stated on the card.
//    Only the FIRST person's work income is moved; a partner's income stays as entered.
//
// 2. "Works" means the plan survives to its last year AND meets the goal — an inheritance target
//    counts. The previous solver only checked for a last-year shortfall, so with an inheritance
//    goal it could name an age the Home status would then mark as short of the goal.

/// What happens if the person stops working at one particular age.
nonisolated struct RetirementAgeOutcome: Equatable {
    let age: Int
    /// No shortfall from this age onward, and the goal is met. A gap BEFORE this age isn't caused by
    /// stopping work, so it doesn't count here — it's reported separately as `earlierGapAge`.
    let works: Bool
    /// Balance at the end of the plan, nominal dollars.
    let endingBalance: Double
    /// How far the ending balance clears the goal, in years of that final year's spending.
    /// nil when the plan doesn't work. 0.0 can legitimately mean "exactly on the line".
    let cushionYears: Double?
    /// The age money permanently runs out, if it does (nil when the plan survives).
    let runOutAge: Int?
    /// The age of the first unmet shortfall at or after this age — even one that later recovers.
    let firstShortfallAge: Int?
    /// The age of a shortfall BEFORE this age, while still working. It exists whatever age they stop at
    /// (a big expense, a locked asset), so the screen shows it as a separate note, not as a verdict on
    /// the retirement age.
    var earlierGapAge: Int? = nil
}

nonisolated struct RetirementScan {
    /// Ascending by age.
    let outcomes: [RetirementAgeOutcome]

    var earliestWorkingAge: Int? {
        outcomes.first(where: { $0.works })?.age
    }

    func outcome(at age: Int) -> RetirementAgeOutcome? {
        outcomes.first(where: { $0.age == age })
    }

    /// The first age at or after `age` where the plan works — "the soonest you could stop and still
    /// be fine, given you want to stop no earlier than this".
    func earliestWorkingAge(atOrAfter age: Int) -> Int? {
        outcomes.first(where: { $0.age >= age && $0.works })?.age
    }
}

nonisolated extension ProjectionEngine {

    /// A copy of the profile in which the first person's work income runs exactly through `age`.
    ///
    /// "Work income" = general-type income that isn't marked as continuing after retirement
    /// (pensions in payout, rental income and life-event income all are, and are left alone), owned by
    /// the first person — or joint, which the engine also measures against the first person.
    static func profile(_ profile: FinancialProfile, retiringAt age: Int) -> FinancialProfile {
        var adjusted = profile
        let firstPersonID = profile.household.people.first?.id
        for i in adjusted.incomeSources.indices {
            let source = adjusted.incomeSources[i]
            guard source.incomeType == .general, !source.continuesAfterRetirement else { continue }
            if let owner = source.ownerID, owner != firstPersonID { continue }   // a partner's income stays as entered
            adjusted.incomeSources[i].endAge = age
        }
        return adjusted
    }

    /// Runs the projection for "stop working at `age`" and summarises it.
    static func evaluateRetirement(
        profile: FinancialProfile,
        at age: Int,
        oneTimeCashEvents: [Int: Double] = [:]
    ) -> RetirementAgeOutcome {
        let referenceAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge
        let result = project(profile: Self.profile(profile, retiringAt: age), oneTimeCashEvents: oneTimeCashEvents)

        guard let lastYear = result.yearByYear.last else {
            return RetirementAgeOutcome(age: age, works: true, endingBalance: 0, cushionYears: nil, runOutAge: nil, firstShortfallAge: nil)
        }

        // An age works only if, from that age onward, the plan never comes up short in ANY year and ends
        // up meeting the goal. A gap in the middle of the plan that later recovers is still a real gap,
        // so it fails. A gap BEFORE the age, while still working, isn't caused by stopping — it's the
        // same whatever age they pick — so it's reported separately instead of failing every age.
        var firstGapFromHere: Int? = nil
        var earlierGap: Int? = nil
        for year in result.yearByYear where year.unmetShortfall > 1 {
            let yearAge = referenceAge + year.yearIndex
            if yearAge >= age {
                if firstGapFromHere == nil { firstGapFromHere = yearAge }
            } else if earlierGap == nil {
                earlierGap = yearAge
            }
        }
        let works = firstGapFromHere == nil && result.goalMet

        // Cushion = (ending balance − goal) / final-year spending, in years. nil when the plan doesn't work.
        let goalAmount: Double = profile.goal.goalType == .leaveInheritance ? profile.goal.inheritanceAmount : 0
        let cushion: Double? = works && lastYear.totalSpending > 0
            ? (result.endingBalance - goalAmount) / lastYear.totalSpending
            : nil

        return RetirementAgeOutcome(
            age: age,
            works: works,
            endingBalance: result.endingBalance,
            cushionYears: cushion,
            runOutAge: result.yearsUntilMoneyRunsOut.map { referenceAge + $0 },
            firstShortfallAge: firstGapFromHere,
            earlierGapAge: earlierGap
        )
    }

    /// Evaluates every whole age from the person's current age through their life expectancy (or the
    /// given range), ascending. `stopAtFirstWorking` ends the scan at the first age that works — enough
    /// for "how soon?", and far cheaper than the full scan the target card and age ladder need.
    static func scanRetirementAges(
        profile: FinancialProfile,
        ages: ClosedRange<Int>? = nil,
        stopAtFirstWorking: Bool = false,
        oneTimeCashEvents: [Int: Double] = [:]
    ) -> RetirementScan {
        let referenceAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge
        let lifeExpectancy = profile.household.people.first?.lifeExpectancy ?? 85
        guard referenceAge <= lifeExpectancy else { return RetirementScan(outcomes: []) }

        let lower = max(ages?.lowerBound ?? referenceAge, referenceAge)
        let upper = min(ages?.upperBound ?? lifeExpectancy, lifeExpectancy)
        guard lower <= upper else { return RetirementScan(outcomes: []) }

        var outcomes: [RetirementAgeOutcome] = []
        for age in lower...upper {
            let outcome = evaluateRetirement(profile: profile, at: age, oneTimeCashEvents: oneTimeCashEvents)
            outcomes.append(outcome)
            if stopAtFirstWorking && outcome.works { break }
        }
        return RetirementScan(outcomes: outcomes)
    }
}

// MARK: - Debug self-check

#if DEBUG
/// Debug-only: checks the scan's definitions against scenarios whose answers don't depend on the exact
/// tax or growth math — they are structural facts. Runs once per debug launch off the main thread;
/// look for the ✅ in the Xcode console. If this prints ❌, the retirement ages on screen can't be trusted.
nonisolated enum RetirementScanCheck {
    static func run() {
        var failures: [String] = []

        func person(age: Int = 50, lifeExpectancy: Int = 85) -> Person {
            Person(name: "Me", currentAge: age, lifeExpectancy: lifeExpectancy)
        }

        // --- 1. The income transformation: caps, extends, and leaves the right things alone ---
        do {
            var profile = FinancialProfile()
            let me = person()
            let partner = Person(name: "Partner", currentAge: 48, lifeExpectancy: 88)
            profile.household.type = .couple
            profile.household.people = [me, partner]
            profile.incomeSources = [
                IncomeSource(name: "Early end", annualAmount: 90_000, ownerID: me.id, startAge: 50, endAge: 60),
                IncomeSource(name: "Late end", annualAmount: 90_000, ownerID: me.id, startAge: 50, endAge: 70),
                IncomeSource(name: "No end", annualAmount: 90_000, ownerID: me.id, startAge: 50, endAge: nil),
                IncomeSource(name: "Joint salary", annualAmount: 10_000, ownerID: nil, startAge: 50, endAge: 60),
                IncomeSource(name: "Partner job", annualAmount: 80_000, ownerID: partner.id, startAge: 48, endAge: 62),
                IncomeSource(name: "Rental", annualAmount: 12_000, ownerID: me.id, startAge: 50, endAge: 55, continuesAfterRetirement: true),
                IncomeSource(name: "Social Security", annualAmount: 30_000, ownerID: me.id, startAge: 67, endAge: nil, incomeType: .socialSecurity)
            ]
            let adjusted = ProjectionEngine.profile(profile, retiringAt: 65).incomeSources
            func end(_ name: String) -> Int? { adjusted.first(where: { $0.name == name })?.endAge }
            if end("Early end") != 65 { failures.append("work income ending before the target should be EXTENDED to it") }
            if end("Late end") != 65 { failures.append("work income ending after the target should be capped to it") }
            if end("No end") != 65 { failures.append("work income with no end should be capped to the target") }
            if end("Joint salary") != 65 { failures.append("joint work income should follow the first person") }
            if end("Partner job") != 62 { failures.append("a partner's work income must stay as entered") }
            if end("Rental") != 55 { failures.append("income marked as continuing must not be touched") }
            if end("Social Security") != nil { failures.append("Social Security must not be touched") }
        }

        // --- 2. Ample money: can stop today, and the outcome carries a real cushion ---
        var rich = FinancialProfile()
        rich.household.people = [person()]
        rich.assets = [Asset(name: "Savings", category: .savings, balance: 20_000_000, annualGrowthRate: 0.04)]
        rich.spending.variableMonthlySpending = 5_000
        let richScan = ProjectionEngine.scanRetirementAges(profile: rich)
        if richScan.earliestWorkingAge != 50 { failures.append("ample savings: earliest working age should be today (got \(String(describing: richScan.earliestWorkingAge)))") }
        if richScan.outcomes.count != 36 { failures.append("scan should cover current age through life expectancy inclusive (36 ages, got \(richScan.outcomes.count))") }
        if (richScan.outcome(at: 50)?.cushionYears ?? 0) < 1 { failures.append("ample savings: cushion should be well over a year of spending") }

        // --- 3. No money, no income: no age works, and the outcome says when money runs out ---
        var broke = FinancialProfile()
        broke.household.people = [person()]
        broke.spending.variableMonthlySpending = 3_000
        let brokeScan = ProjectionEngine.scanRetirementAges(profile: broke)
        if brokeScan.earliestWorkingAge != nil { failures.append("no assets and no income: nothing should work") }
        if brokeScan.outcome(at: 50)?.runOutAge == nil { failures.append("a failing outcome should report when money runs out") }
        if brokeScan.outcome(at: 50)?.cushionYears != nil { failures.append("a failing outcome should have no cushion") }

        // --- 4. The goal counts: a huge inheritance target can't be met by the same savings ---
        var inherit = rich
        inherit.goal.goalType = .leaveInheritance
        inherit.goal.inheritanceAmount = 500_000_000
        if ProjectionEngine.scanRetirementAges(profile: inherit, stopAtFirstWorking: true).earliestWorkingAge != nil {
            failures.append("an unreachable inheritance goal must make every age fail")
        }

        // --- 5. stopAtFirstWorking stops, and agrees with the full scan ---
        let quick = ProjectionEngine.scanRetirementAges(profile: rich, stopAtFirstWorking: true)
        if quick.outcomes.count != 1 || quick.earliestWorkingAge != richScan.earliestWorkingAge {
            failures.append("stopAtFirstWorking should stop at the first working age and match the full scan")
        }

        // --- 6. Working longer never hurts a plan whose only income is salary ---
        var worker = FinancialProfile()
        worker.household.people = [person(age: 55, lifeExpectancy: 90)]
        worker.assets = [Asset(name: "401k", category: .retirement401k, balance: 300_000, annualGrowthRate: 0.05)]
        worker.incomeSources = [IncomeSource(name: "Salary", annualAmount: 120_000, ownerID: worker.household.people[0].id, startAge: 55, endAge: 60)]
        worker.spending.variableMonthlySpending = 5_000
        let workerScan = ProjectionEngine.scanRetirementAges(profile: worker)
        if let earliest = workerScan.earliestWorkingAge {
            let laterFailures = workerScan.outcomes.filter { $0.age > earliest && !$0.works }
            if !laterFailures.isEmpty { failures.append("once a salary plan works, later retirement ages should too (failed at \(laterFailures.map(\.age)))") }
        }
        // And the extension is real: retiring at 65 must beat what the as-entered plan (salary to 60) gives.
        let asEntered = ProjectionEngine.project(profile: worker)
        if let at65 = workerScan.outcome(at: 65), at65.endingBalance <= asEntered.endingBalance {
            failures.append("retiring at 65 should end richer than the as-entered plan that stops work at 60")
        }

        if failures.isEmpty {
            print("✅ Retirement scan check passed — the scan's definitions behave as intended.")
        } else {
            print("❌ Retirement scan check FAILED: \(failures.joined(separator: "; "))")
        }
    }
}
#endif
