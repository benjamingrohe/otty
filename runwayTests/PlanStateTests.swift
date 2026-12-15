import XCTest
@testable import runway

/// The five plan states Home shows, and the gap bridge that moves a plan between them.
final class PlanStateTests: XCTestCase {

    private let year = 2026

    private func makeProfile(
        age: Int = 55,
        assets: [Asset],
        incomes: [IncomeSource] = [],
        monthlySpending: Double
    ) -> FinancialProfile {
        var profile = FinancialProfile()
        profile.household.type = .individual
        profile.household.people = [Person(name: "Test", currentAge: age, lifeExpectancy: 85)]
        profile.assets = assets
        profile.incomeSources = incomes
        profile.spending.variableMonthlySpending = monthlySpending
        return profile
    }

    private func state(_ profile: FinancialProfile) -> PlanStateSummary {
        PlanStateCalculator.summarize(profile: profile, currentYear: year, earliestAge: nil)
    }

    func testPlentyOfSavingsIsComfortable() {
        let summary = state(makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 4_000_000, annualGrowthRate: 0.03)],
            monthlySpending: 3000
        ))
        XCTAssertEqual(summary.state, .comfortable)
        XCTAssertNil(summary.gap)
        XCTAssertGreaterThan(summary.leftAtEnd, 0)
        XCTAssertNotNil(summary.holdsInWeakerMarkets)
    }

    func testRunningOutIsNotSupported() {
        let summary = state(makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 150_000, annualGrowthRate: 0.02)],
            monthlySpending: 5000
        ))
        XCTAssertEqual(summary.state, .notSupported)
        XCTAssertNotNil(summary.runOutAge)
        XCTAssertLessThan(summary.runOutAge ?? 999, 85)
    }

    /// Savings run out before 60 and the 401(k) is locked until then: a gap, and drawing the
    /// 401(k) early covers it, so it's on track with one thing to plan.
    private var lockedUntil60: FinancialProfile {
        makeProfile(
            assets: [
                Asset(name: "Savings", category: .savings, balance: 80_000, annualGrowthRate: 0.02),
                Asset(name: "401k", category: .retirement401k, balance: 2_000_000, annualGrowthRate: 0.05)
            ],
            monthlySpending: 4000
        )
    }

    func testGapA401kCanCoverIsBridgeable() {
        let summary = state(lockedUntil60)
        XCTAssertEqual(summary.state, .bridgeableGap)
        XCTAssertTrue(summary.state.isOnTrack)
        let gap = try! XCTUnwrap(summary.gap)
        XCTAssertTrue(gap.bridges.contains { bridge in
            if case .early401k = bridge.kind { return bridge.covers }
            return false
        })
    }

    func testChoosingTheBridgeMakesThePlanSimplyOnTrack() {
        let before = state(lockedUntil60)
        let gap = try! XCTUnwrap(before.gap)
        var profile = lockedUntil60
        profile.assets[1].plannedEarlyAccessYear = gap.startYear
        let after = state(profile)
        XCTAssertNil(after.gap, "with the 401(k) drawn early, every year is paid for")
        XCTAssertTrue(after.state == .comfortable || after.state == .tight)
    }

    /// Savings run out at 56 and nothing can pay the bills until a pension starts at 60: the plan
    /// recovers, but nothing the person owns can cover the lean years.
    func testGapNothingCanCoverIsNotOnTrackYet() {
        let summary = state(makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 80_000, annualGrowthRate: 0.02)],
            incomes: [IncomeSource(name: "Pension", annualAmount: 130_000, startAge: 60, endAge: nil)],
            monthlySpending: 4000
        ))
        XCTAssertEqual(summary.state, .unbridgeableGap)
        XCTAssertFalse(summary.state.isOnTrack)
        let gap = try! XCTUnwrap(summary.gap)
        XCTAssertFalse(gap.isBridgeable)
        XCTAssertGreaterThan(gap.totalShort, 0)
        XCTAssertFalse(gap.leanYears.isEmpty)
    }

    func testWaysNeverSuggestCuttingSpendingToAlmostNothing() {
        let profile = makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 50_000, annualGrowthRate: 0.02)],
            monthlySpending: 6000
        )
        let summary = state(profile)
        for way in summary.waysThrough where way.title.hasPrefix("Spend") {
            XCTAssertFalse(way.detail.contains("to $0"), way.detail)
        }
    }

    func testCompactMoney() {
        XCTAssertEqual(PlanStateCalculator.compactMoney(271_400), "$271k")
        XCTAssertEqual(PlanStateCalculator.compactMoney(1_240_000), "$1.24M")
        XCTAssertEqual(PlanStateCalculator.compactMoney(9_500), "$9,500")
    }

    // MARK: Home: what-ifs and the stop-age ladder

    func testWhatIfIsShownAsDifferenceFromPlan() {
        var profile = makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 1_500_000, annualGrowthRate: 0.03)],
            monthlySpending: 4000
        )
        let start = Calendar.current.component(.year, from: Date()) + 1
        profile.savedLifeScenarios = [
            LifeScenario(name: "Spend less", createdDate: Date(), startYear: start, newMonthlyVariableSpending: 3000),
            LifeScenario(name: "Spend a lot more", createdDate: Date().addingTimeInterval(-60), startYear: start, newMonthlyVariableSpending: 20_000)
        ]
        let items = ExploringCalculator.summarize(profile: profile, endAge: 85)
        XCTAssertEqual(items.map(\.name), ["Spend less", "Spend a lot more"])
        XCTAssertTrue(items[0].difference.hasSuffix("more left at 85"), items[0].difference)
        XCTAssertFalse(items[0].isWorse)
        XCTAssertTrue(items[1].difference.hasPrefix("Money would run out at"), items[1].difference)
        XCTAssertTrue(items[1].isWorse)
        XCTAssertEqual(items[0].when, "From \(String(start))")
    }

    func testLadderIncludesTargetAge() {
        var profile = makeProfile(
            age: 50,
            assets: [Asset(name: "Savings", category: .savings, balance: 2_000_000, annualGrowthRate: 0.03)],
            incomes: [IncomeSource(name: "Job", annualAmount: 90_000, ownerID: nil, startAge: 50, endAge: 67)],
            monthlySpending: 4000
        )
        let ladder = RetirementLadderCalculator.build(profile: profile, earliestAge: nil, targetAge: 63)
        XCTAssertNotNil(ladder)
        XCTAssertEqual(ladder?.rungs.first(where: \.isTarget)?.age, 63)
        XCTAssertTrue(ladder?.rungs.allSatisfy { $0.leftAtEnd != 0 || $0.verdict == .fails } ?? false)
    }
}
