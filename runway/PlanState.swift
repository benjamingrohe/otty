import Foundation

// MARK: - The five plan states
//
// Home answers two questions and nothing else decides the state:
//   1. Does the money last to the end of the plan?
//   2. Is every year along the way paid for — by income, cash, or something the person
//      has chosen to sell or draw?
// Only "yes" to both is on track. A gap (question 2 fails, question 1 passes) splits in two:
// if something the person owns could cover it, it's a decision to make (still on track, one
// amber line); if nothing can, it's "not on track yet", because money that arrives in 2035
// can't pay 2030's bills.

nonisolated struct PlanStateSummary {
    enum State: Equatable {
        /// Every year paid for, money lasts, more than a year of spending left over.
        case comfortable
        /// Same, but less than a year of spending left over (or short of an inheritance goal).
        case tight
        /// Cash runs short for a few years, and something the person owns can cover it.
        case bridgeableGap
        /// Cash runs short for a few years, and nothing the person owns can cover it in time.
        case unbridgeableGap
        /// Money runs out before the end of the plan.
        case notSupported

        var isOnTrack: Bool { self == .comfortable || self == .tight || self == .bridgeableGap }
    }

    /// What the headline answers, from the person's own retirement choice.
    enum Framing: Equatable {
        /// They named an age: "You can stop at 62".
        case target(Int)
        /// "As soon as I can": "You could stop at 57".
        case earliest(Int)
        /// No age in play (not sure, or already stopped): "Your money lasts past 85".
        case lasts
    }

    let state: State
    let framing: Framing
    let currentAge: Int
    let currentYear: Int
    /// The age the plan runs to (first person's life expectancy).
    let endAge: Int
    /// Balance left at the end of the plan (nominal).
    let leftAtEnd: Double
    /// 0 for "spend it all"; the amount for "leave an inheritance".
    let goalAmount: Double
    let isInheritanceGoal: Bool
    /// Years of final-year spending left over after the goal. nil when the money runs out.
    let cushionYears: Double?
    let runOutAge: Int?
    let runOutYear: Int?
    /// Does it still work if every asset grows 2 points slower? Only checked when on track.
    let holdsInWeakerMarkets: Bool?
    /// When it doesn't hold: true if the money would run out, false if it would only leave a cash gap.
    let weakerMarketsRunOut: Bool
    /// Set for both gap states.
    let gap: GapAnalysis?
    /// Ways through (gap you can't bridge) or ways back (not supported). At most three.
    let waysThrough: [WayThrough]

    var endYear: Int { currentYear + max(endAge - currentAge, 0) }

    /// The age the headline is about, if any.
    var stopAge: Int? {
        switch framing {
        case .target(let age), .earliest(let age): return age
        case .lasts: return nil
        }
    }

    /// Above this many years of cushion, "plenty to spare" reads better than a count.
    static let plentyYears = 10.0
    /// Less than this many years of cushion counts as tight.
    static let tightYears = 1.0
}

/// A gap: years where the bills can't be paid, even though the plan recovers later.
nonisolated struct GapAnalysis {
    struct LeanYear: Identifiable {
        let year: Int
        let age: Int
        let short: Double
        var id: Int { year }
    }

    let startYear: Int
    /// The last year with bills that can't be paid.
    let endYear: Int
    let startAge: Int
    /// The year money is fine again (nil if it never is within the plan).
    let recoversYear: Int?
    let leanYears: [LeanYear]
    /// Bills that can't be paid, all lean years together.
    let totalShort: Double

    // "What we checked", in the order the engine would reach for them.
    /// How much of the gap drawing a 401(k) early would pay (best single account, after penalty and tax).
    let early401kCovers: Double
    let has401k: Bool
    /// How much of the gap selling a home at the start of the gap would pay (best single home).
    let homeCovers: Double
    let hasHome: Bool
    /// What's still unpaid with every owned asset used together.
    let stillShort: Double

    /// Every way the person's own assets could cover it, each with its cost.
    let bridges: [Bridge]

    var years: Int { endYear - startYear + 1 }
    var isBridgeable: Bool { bridges.contains(where: \.covers) }
}

/// One way to cover a gap with something the person owns.
nonisolated struct Bridge: Identifiable {
    enum Kind {
        case sellHome(assetID: UUID, year: Int)
        case early401k(assetID: UUID, year: Int)
        case both(homeID: UUID, k401ID: UUID, year: Int)
    }

    let id = UUID()
    let kind: Kind
    let title: String
    let detail: String
    /// The trade-off, in one line ("Penalty and tax: about $47k").
    let cost: String
    /// True when it pays every lean year on its own.
    let covers: Bool
    /// How much of the gap it pays when it doesn't cover all of it.
    let covered: Double
}

/// One realistic change that gets through a gap or back to a plan that works.
nonisolated struct WayThrough: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    /// "Works", or how far it gets ("Gets you to 80").
    let result: String
    let works: Bool
    /// Tagged so people can judge whether it's realistic.
    let isBigChange: Bool
}

nonisolated enum PlanStateCalculator {

    /// The one plan Home, the charts, the check-in and the what-ifs all describe: the person stops
    /// at their target, or at the earliest age that works if they want to stop as soon as they can,
    /// or as entered when no age is in play.
    static func plan(for profile: FinancialProfile, earliestAge: Int?) -> (profile: FinancialProfile, framing: PlanStateSummary.Framing) {
        if let stated = profile.goal.statedTargetAge {
            let range = profile.household.retirementAgeRange
            let target = min(max(stated, range.lowerBound), range.upperBound)
            return (ProjectionEngine.profile(profile, retiringAt: target), .target(target))
        }
        if profile.goal.retirementIntent == .asSoonAsPossible, let earliest = earliestAge {
            return (ProjectionEngine.profile(profile, retiringAt: earliest), .earliest(earliest))
        }
        return (profile, .lasts)
    }

    static func summarize(profile: FinancialProfile, currentYear: Int, earliestAge: Int?) -> PlanStateSummary {
        let currentAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge
        let endAge = profile.household.people.first?.lifeExpectancy ?? 85
        let isInheritance = profile.goal.goalType == .leaveInheritance
        let goalAmount = isInheritance ? profile.goal.inheritanceAmount : 0

        let (planProfile, framing) = plan(for: profile, earliestAge: earliestAge)

        let result = ProjectionEngine.project(profile: planProfile)
        let lastYear = result.yearByYear.last

        func make(_ state: PlanStateSummary.State, cushion: Double? = nil, holds: (holds: Bool, runsOut: Bool)? = nil, gap: GapAnalysis? = nil, ways: [WayThrough] = []) -> PlanStateSummary {
            PlanStateSummary(
                state: state,
                framing: framing,
                currentAge: currentAge,
                currentYear: currentYear,
                endAge: endAge,
                leftAtEnd: max(result.endingBalance, 0),
                goalAmount: goalAmount,
                isInheritanceGoal: isInheritance,
                cushionYears: cushion,
                runOutAge: result.yearsUntilMoneyRunsOut.map { currentAge + $0 },
                runOutYear: result.yearsUntilMoneyRunsOut.map { currentYear + $0 },
                holdsInWeakerMarkets: holds?.holds,
                weakerMarketsRunOut: holds?.runsOut ?? false,
                gap: gap,
                waysThrough: ways
            )
        }

        // 1. Does the money last?
        if let runOut = result.yearsUntilMoneyRunsOut {
            let ways = waysBack(profile: profile, planProfile: planProfile, framing: framing, currentAge: currentAge, currentYear: currentYear, endAge: endAge, runOutIndex: runOut, earliestAge: earliestAge)
            return make(.notSupported, ways: ways)
        }

        // 2. Is every year paid for?
        if result.firstShortfallYear != nil,
           let gap = analyzeGap(planProfile: planProfile, result: result, currentAge: currentAge, currentYear: currentYear, endAge: endAge) {
            if gap.isBridgeable {
                return make(.bridgeableGap, gap: gap)
            }
            let ways = waysThroughGap(planProfile: planProfile, gap: gap, currentYear: currentYear)
            return make(.unbridgeableGap, gap: gap, ways: ways)
        }

        // On track: how much room is left?
        let spendingAtEnd = lastYear?.totalSpending ?? 0
        let cushion = spendingAtEnd > 0 ? (result.endingBalance - goalAmount) / spendingAtEnd : PlanStateSummary.plentyYears + 1
        let holds = holdsWithLowerReturns(planProfile)
        if !result.goalMet || cushion < PlanStateSummary.tightYears {
            return make(.tight, cushion: max(cushion, 0), holds: holds)
        }
        return make(.comfortable, cushion: cushion, holds: holds)
    }

    // MARK: - Stress check

    static let stressPoints = 2.0

    static func holdsWithLowerReturns(_ planProfile: FinancialProfile) -> (holds: Bool, runsOut: Bool) {
        var stressed = planProfile
        for i in stressed.assets.indices {
            stressed.assets[i].annualGrowthRate = max(stressed.assets[i].annualGrowthRate - stressPoints / 100, 0)
        }
        let result = ProjectionEngine.project(profile: stressed)
        let holds = result.yearsUntilMoneyRunsOut == nil && result.firstShortfallYear == nil && result.goalMet
        return (holds, result.yearsUntilMoneyRunsOut != nil)
    }

    // MARK: - The gap

    private static func unpaid(_ result: ProjectionResult) -> Double {
        result.yearByYear.reduce(0) { $0 + $1.unmetShortfall }
    }

    /// A result "covers" the gap when no year is left unpaid and the money still lasts.
    private static func coversEverything(_ result: ProjectionResult) -> Bool {
        result.firstShortfallYear == nil && result.yearsUntilMoneyRunsOut == nil
    }

    static func analyzeGap(planProfile: FinancialProfile, result: ProjectionResult, currentAge: Int, currentYear: Int, endAge: Int) -> GapAnalysis? {
        let lean = result.yearByYear
            .filter { $0.unmetShortfall > 1 }
            .map { GapAnalysis.LeanYear(year: currentYear + $0.yearIndex, age: currentAge + $0.yearIndex, short: $0.unmetShortfall) }
        guard let first = lean.first, let last = lean.last else { return nil }
        let startIndex = first.year - currentYear
        let total = lean.reduce(0) { $0 + $1.short }

        // Homes: sell at the start of the gap (only homes not already sold by then).
        var homeResults: [(asset: Asset, result: ProjectionResult)] = []
        for asset in planProfile.assets where asset.category == .realEstate {
            if let sale = asset.plannedSaleYear, sale <= first.year { continue }
            var test = planProfile
            if let i = test.assets.firstIndex(where: { $0.id == asset.id }) { test.assets[i].plannedSaleYear = first.year }
            homeResults.append((asset, ProjectionEngine.project(profile: test)))
        }

        // 401(k)s: draw early from the start of the gap (only ones not already drawn early).
        var k401Results: [(asset: Asset, result: ProjectionResult)] = []
        for asset in planProfile.assets where asset.category == .retirement401k && asset.plannedEarlyAccessYear == nil {
            let test = ProjectionEngine.project(profile: planProfile, earlyAccess401kAssetID: asset.id, earlyAccess401kFromYearIndex: startIndex)
            k401Results.append((asset, test))
        }

        let bestHome = homeResults.min(by: { unpaid($0.result) < unpaid($1.result) })
        let best401k = k401Results.min(by: { unpaid($0.result) < unpaid($1.result) })

        // Everything together: the best home sold AND the best 401(k) drawn early.
        var combined: ProjectionResult? = nil
        if let home = bestHome, let k401 = best401k {
            var test = planProfile
            if let i = test.assets.firstIndex(where: { $0.id == home.asset.id }) { test.assets[i].plannedSaleYear = first.year }
            combined = ProjectionEngine.project(profile: test, earlyAccess401kAssetID: k401.asset.id, earlyAccess401kFromYearIndex: startIndex)
        }
        let stillShort = combined.map(unpaid) ?? bestHome.map { unpaid($0.result) } ?? best401k.map { unpaid($0.result) } ?? total

        let endLabel = "\(endAgeLabel(endAge))"
        var bridges: [Bridge] = []
        for (asset, test) in homeResults {
            let detail = asset.plannedSaleYear.map { "Instead of \(String($0)). Downsize or rent after." }
                ?? "You haven't planned to sell it. Downsize or rent after."
            bridges.append(Bridge(
                kind: .sellHome(assetID: asset.id, year: first.year),
                title: "Sell \(asset.name.lowercased() == "house" || asset.name.lowercased() == "home" ? "the house" : asset.name) in \(String(first.year))",
                detail: detail,
                cost: "Left at \(endLabel): \(compactMoney(result.endingBalance)) → \(compactMoney(test.endingBalance))",
                covers: coversEverything(test),
                covered: max(total - unpaid(test), 0)
            ))
        }
        let sameNameCount = { (name: String) in planProfile.assets.filter { $0.category == .retirement401k && $0.name == name }.count }
        for (asset, test) in k401Results {
            var withdrawn = 0.0, penaltyAndTax = 0.0
            for year in test.yearByYear where year.yearIndex >= startIndex && year.yearIndex <= last.year - currentYear {
                if let snap = year.assetSnapshots.first(where: { $0.assetID == asset.id }) {
                    withdrawn += max(-snap.netContribution, 0)
                    penaltyAndTax += snap.taxPaid
                }
            }
            guard withdrawn > 1 else { continue }   // never touched: not a real option
            let owner = planProfile.ownerName(for: asset.ownerID)
            let label = sameNameCount(asset.name) > 1 && asset.ownerID != nil ? "\(owner)'s \(asset.name)" : asset.name
            let perYear = withdrawn / Double(max(last.year - first.year + 1, 1))
            bridges.append(Bridge(
                kind: .early401k(assetID: asset.id, year: first.year),
                title: "Draw from \(label) early",
                detail: "About \(compactMoney(perYear)) a year, \(String(first.year))–\(String(last.year)).",
                cost: "Penalty and tax: about \(compactMoney(penaltyAndTax))",
                covers: coversEverything(test),
                covered: max(total - unpaid(test), 0)
            ))
        }
        // Neither alone, but both together.
        if !bridges.contains(where: \.covers), let home = bestHome, let k401 = best401k, let combined, coversEverything(combined) {
            bridges.append(Bridge(
                kind: .both(homeID: home.asset.id, k401ID: k401.asset.id, year: first.year),
                title: "Sell the house and draw your 401(k) early",
                detail: "Neither covers it alone; together they do.",
                cost: "Left at \(endLabel): \(compactMoney(result.endingBalance)) → \(compactMoney(combined.endingBalance))",
                covers: true,
                covered: total
            ))
        }
        // Covering options first, then by how much they pay.
        bridges.sort { ($0.covers ? 1 : 0, $0.covered) > ($1.covers ? 1 : 0, $1.covered) }

        return GapAnalysis(
            startYear: first.year,
            endYear: last.year,
            startAge: first.age,
            recoversYear: result.shortfallRecoveryYearIndex.map { currentYear + $0 },
            leanYears: lean,
            totalShort: total,
            early401kCovers: best401k.map { max(total - unpaid($0.result), 0) } ?? 0,
            has401k: !k401Results.isEmpty,
            homeCovers: bestHome.map { max(total - unpaid($0.result), 0) } ?? 0,
            hasHome: !homeResults.isEmpty,
            stillShort: stillShort,
            bridges: bridges
        )
    }

    // MARK: - Ways through a gap nothing can bridge

    /// Extra yearly income above this isn't a realistic suggestion.
    static let realisticExtraIncomeCap = PlanTipsEngine.realisticExtraIncomeCap
    /// A spending cut must leave at least this share of today's flexible spending.
    static let minimumSpendingShare = PlanTipsEngine.minimumSpendingShareAfterCut
    /// A cut bigger than this share of flexible spending gets a "big change" tag.
    static let bigCutShare = 1.0 / 3.0

    static func waysThroughGap(planProfile: FinancialProfile, gap: GapAnalysis, currentYear: Int) -> [WayThrough] {
        var ways: [WayThrough] = []
        let flexible = planProfile.spending.variableMonthlySpending
        let throughIndex = (gap.recoversYear ?? (gap.endYear + 1)) - currentYear

        let cut = -ProjectionEngine.solveMonthlySpendingAdjustmentForGap(for: planProfile, throughYearIndex: throughIndex)
        if cut > 1, flexible - cut >= flexible * minimumSpendingShare {
            ways.append(WayThrough(
                title: "Spend \(money(roundUp(cut, to: 10)))/mo less",
                detail: "Your flexible spending goes from \(money(flexible)) to \(money(flexible - roundUp(cut, to: 10))).",
                result: "Works",
                works: true,
                isBigChange: cut > flexible * bigCutShare
            ))
        }

        let income = ProjectionEngine.solveAdditionalIncomeForGap(for: planProfile, startYearIndex: gap.startYear - currentYear, throughYearIndex: gap.endYear - currentYear)
        if income > 1, income <= realisticExtraIncomeCap {
            ways.append(WayThrough(
                title: "Earn about \(compactMoney(roundUp(income, to: 500))) a year, \(String(gap.startYear))–\(String(gap.endYear))",
                detail: "Part-time work or consulting until the gap closes.",
                result: "Works",
                works: true,
                isBigChange: false
            ))
        }

        // Nothing realistic closes it alone: show how far a real but sizeable cut gets.
        if ways.isEmpty, flexible > 0 {
            let partialCut = roundUp(flexible * bigCutShare, to: 50)
            var test = planProfile
            test.spending.variableMonthlySpending = flexible - partialCut
            let left = unpaid(ProjectionEngine.project(profile: test))
            if left < gap.totalShort - 1 {
                ways.append(WayThrough(
                    title: "Spend \(money(partialCut))/mo less",
                    detail: "A third of your flexible spending. Helps, but isn't enough on its own.",
                    result: left < 1 ? "Works" : "Leaves \(compactMoney(left))",
                    works: left < 1,
                    isBigChange: true
                ))
            }
        }

        if gap.stillShort < gap.totalShort - 1, gap.stillShort > 1 {
            ways.append(WayThrough(
                title: gap.hasHome && gap.has401k ? "Use your home and 401(k) as well" : (gap.hasHome ? "Sell your home sooner" : "Draw your 401(k) early"),
                detail: "Covers part of it: \(compactMoney(gap.totalShort - gap.stillShort)) of \(compactMoney(gap.totalShort)).",
                result: "Leaves \(compactMoney(gap.stillShort))",
                works: false,
                isBigChange: false
            ))
        }
        return Array(ways.prefix(3))
    }

    // MARK: - Ways back when the money runs out

    static func waysBack(profile: FinancialProfile, planProfile: FinancialProfile, framing: PlanStateSummary.Framing, currentAge: Int, currentYear: Int, endAge: Int, runOutIndex: Int, earliestAge: Int?) -> [WayThrough] {
        var ways: [WayThrough] = []
        let flexible = planProfile.spending.variableMonthlySpending

        // Keep working longer.
        let fromAge: Int? = {
            switch framing {
            case .target(let age), .earliest(let age): return age + 1
            case .lasts: return nil
            }
        }()
        if let fromAge, fromAge <= endAge {
            let scan = ProjectionEngine.scanRetirementAges(profile: profile, ages: fromAge...endAge, stopAtFirstWorking: true)
            if let age = scan.earliestWorkingAge, let outcome = scan.outcome(at: age) {
                ways.append(keepWorking(outcome, title: "Stop working at \(age)", detail: "\(age - fromAge + 1) more year\(age - fromAge + 1 == 1 ? "" : "s") of your current income.", isBigChange: age - fromAge >= 5))
            }
        } else if let earliest = earliestAge, earliest > currentAge {
            let outcome = ProjectionEngine.evaluateRetirement(profile: profile, at: earliest)
            ways.append(keepWorking(outcome, title: "Keep working until \(earliest)", detail: "The earliest age your money lasts to the end.", isBigChange: earliest - currentAge >= 8))
        }

        // Spend less.
        let cut = -ProjectionEngine.solveMonthlySpendingAdjustment(for: planProfile)
        if cut > 1, flexible - cut >= flexible * minimumSpendingShare {
            ways.append(WayThrough(
                title: "Spend \(money(roundUp(cut, to: 10)))/mo less",
                detail: "Your flexible spending goes from \(money(flexible)) to \(money(flexible - roundUp(cut, to: 10))).",
                result: "Works",
                works: true,
                isBigChange: cut > flexible * bigCutShare
            ))
        }

        // Sell a home the plan keeps (or sells late) the year before the money runs out.
        let saleYear = max(currentYear + runOutIndex - 1, currentYear)
        for asset in planProfile.assets where asset.category == .realEstate {
            if let sale = asset.plannedSaleYear, sale <= saleYear { continue }
            var test = planProfile
            if let i = test.assets.firstIndex(where: { $0.id == asset.id }) { test.assets[i].plannedSaleYear = saleYear }
            let r = ProjectionEngine.project(profile: test)
            let works = r.yearsUntilMoneyRunsOut == nil && r.firstShortfallYear == nil
            let result = works ? "Works" : (r.yearsUntilMoneyRunsOut.map { "Gets you to \(currentAge + $0)" } ?? "Leaves a gap")
            guard works || (r.yearsUntilMoneyRunsOut ?? 0) > runOutIndex else { continue }
            ways.append(WayThrough(title: "Sell the house in \(String(saleYear)) and downsize", detail: "Frees about \(compactMoney(max(asset.balance - asset.mortgageBalance, 0))) in today's money.", result: result, works: works, isBigChange: false))
            break
        }

        // No single change works: try a mix of smaller ones (a third less flexible spending,
        // plus selling a home the plan keeps), and otherwise say how far the cut alone gets.
        if !ways.contains(where: \.works), flexible > 0 {
            let partialCut = roundUp(flexible * bigCutShare, to: 50)
            var test = planProfile
            test.spending.variableMonthlySpending = flexible - partialCut
            var mixTitle = "Spend \(money(partialCut))/mo less"
            if let home = planProfile.assets.first(where: { $0.category == .realEstate && ($0.plannedSaleYear ?? Int.max) > saleYear }),
               let i = test.assets.firstIndex(where: { $0.id == home.id }) {
                test.assets[i].plannedSaleYear = saleYear
                mixTitle += " and sell the house in \(String(saleYear))"
            }
            let r = ProjectionEngine.project(profile: test)
            let works = r.yearsUntilMoneyRunsOut == nil && r.firstShortfallYear == nil
            let reach = r.yearsUntilMoneyRunsOut.map { currentAge + $0 }
            if works || (reach ?? 0) > currentAge + runOutIndex {
                ways.append(WayThrough(
                    title: mixTitle,
                    detail: "A third of your flexible spending\(mixTitle.contains("house") ? ", plus the house" : ""). Build on it in What if.",
                    result: works ? "Works" : "Gets you to \(reach ?? endAge)",
                    works: works,
                    isBigChange: true
                ))
            }
        }

        // Working options first.
        ways.sort { ($0.works ? 1 : 0) > ($1.works ? 1 : 0) }
        return Array(ways.prefix(3))
    }

    /// Working longer only "works" if every year is paid for, the working years included.
    private static func keepWorking(_ outcome: RetirementAgeOutcome, title: String, detail: String, isBigChange: Bool) -> WayThrough {
        WayThrough(
            title: title,
            detail: detail,
            result: outcome.earlierGapAge.map { "Cash still runs short at \($0)" } ?? "Works",
            works: outcome.works && outcome.earlierGapAge == nil,
            isBigChange: isBigChange
        )
    }

    // MARK: - Formatting

    static func money(_ value: Double) -> String {
        value.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
    }

    /// "$271k", "$1.24M": for totals people read at a glance.
    static func compactMoney(_ value: Double) -> String {
        let v = abs(value)
        let sign = value < 0 ? "−" : ""
        if v >= 1_000_000 {
            let millions = (v / 1_000_000).formatted(.number.precision(.fractionLength(v >= 10_000_000 ? 1 : 2)))
            return sign + AppCurrency.withSymbol(millions + "M")
        }
        if v >= 10_000 { return sign + AppCurrency.withSymbol("\(Int((v / 1_000).rounded()))k") }
        return sign + money(v)
    }

    static func roundUp(_ value: Double, to step: Double) -> Double {
        (value / step).rounded(.up) * step
    }

    static func endAgeLabel(_ age: Int) -> String { "\(age)" }
}
