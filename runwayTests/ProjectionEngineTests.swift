import XCTest
@testable import runway

final class ProjectionEngineTests: XCTestCase {

    // MARK: - Fixture builders

    private func makeProfile(
        people: [Person] = [Person(name: "Test", currentAge: 50, lifeExpectancy: 85)],
        householdType: HouseholdType = .individual,
        assets: [Asset] = [],
        incomeSources: [IncomeSource] = [],
        variableMonthlySpending: Double = 0,
        fixedExpenses: [FixedExpense] = [],
        goal: RetirementGoal = RetirementGoal()
    ) -> FinancialProfile {
        var profile = FinancialProfile()
        profile.household.type = householdType
        profile.household.people = people
        profile.assets = assets
        profile.incomeSources = incomeSources
        profile.spending.variableMonthlySpending = variableMonthlySpending
        profile.spending.fixedExpenses = fixedExpenses
        profile.goal = goal
        return profile
    }

    // MARK: - Basic solvency

    func testAmpleAssetsProduceGreenStatus() {
        let profile = makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 2_000_000, annualGrowthRate: 0.02)],
            variableMonthlySpending: 3000
        )
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertEqual(result.status, .green)
        XCTAssertNil(result.yearsUntilMoneyRunsOut)
        XCTAssertNil(result.firstShortfallYear)
    }

    func testNoAssetsAndSpendingProducesImmediateShortfall() {
        let profile = makeProfile(assets: [], variableMonthlySpending: 5000)
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertEqual(result.firstShortfallYear, 0)
        XCTAssertNotEqual(result.status, .green)
    }

    func testZeroEverythingDoesNotReportAShortfall() {
        let profile = makeProfile(assets: [], variableMonthlySpending: 0)
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertNil(result.firstShortfallYear, "no spending and no assets needed shouldn't register as a shortfall")
    }

    // MARK: - Locked assets

    func test401kOnlyBeforeAge60ProducesImmediateShortfall() {
        let profile = makeProfile(
            people: [Person(name: "Test", currentAge: 50, lifeExpectancy: 85)],
            assets: [Asset(name: "401k", category: .retirement401k, balance: 1_000_000, annualGrowthRate: 0.06)],
            variableMonthlySpending: 3000
        )
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertEqual(result.firstShortfallYear, 0, "401(k) is locked until 60, so spending starting today should immediately show a shortfall")
    }

    func test401kBecomesAvailableExactlyAtAge60() {
        // Person is 55 now, so age 60 lands at yearIndex 5.
        let profile = makeProfile(
            people: [Person(name: "Test", currentAge: 55, lifeExpectancy: 85)],
            assets: [Asset(name: "401k", category: .retirement401k, balance: 2_000_000, annualGrowthRate: 0.06)],
            variableMonthlySpending: 1000
        )
        let result = ProjectionEngine.project(profile: profile)

        let beforeUnlock = result.yearByYear.first { $0.yearIndex == 4 }
        let atUnlock = result.yearByYear.first { $0.yearIndex == 5 }
        let snapshotBefore = beforeUnlock?.assetSnapshots.first { $0.category == .retirement401k }
        let snapshotAt = atUnlock?.assetSnapshots.first { $0.category == .retirement401k }

        XCTAssertEqual(snapshotBefore?.isAvailable, false, "still locked the year before turning 60")
        XCTAssertEqual(snapshotAt?.isAvailable, true, "unlocked the year they turn 60")
    }

    // MARK: - Warning vs. Red status (temporary vs. permanent failure)

    func testTemporaryShortfallThatFullyRecoversIsWarningNotRed() {
        // A small taxable cushion runs out almost immediately, but a very large
        // 401(k) unlocks a couple years later and easily covers the rest of the
        // plan — this should read as a recoverable "warning," not a permanent "red."
        let profile = makeProfile(
            people: [Person(name: "Test", currentAge: 58, lifeExpectancy: 70)],
            assets: [
                Asset(name: "Savings", category: .savings, balance: 5_000, annualGrowthRate: 0.02),
                Asset(name: "401k", category: .retirement401k, balance: 5_000_000, annualGrowthRate: 0.06)
            ],
            variableMonthlySpending: 4000
        )
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertEqual(result.status, .warning)
        XCTAssertNil(result.yearsUntilMoneyRunsOut, "should recover permanently once the 401(k) unlocks")
        XCTAssertNotNil(result.firstShortfallYear, "the early temporary gap should still be flagged")
    }

    func testShortfallBeforeAndAfterUnlockIsNotWarning() {
        // 401(k) balance is too small to sustain spending even after it unlocks —
        // a genuine, permanent failure, not a "recovers" warning.
        let profile = makeProfile(
            people: [Person(name: "Test", currentAge: 50, lifeExpectancy: 90)],
            assets: [Asset(name: "401k", category: .retirement401k, balance: 50_000, annualGrowthRate: 0.06)],
            variableMonthlySpending: 4000
        )
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertNotNil(result.yearsUntilMoneyRunsOut, "balance is too small to ever fully recover")
        XCTAssertNotEqual(result.status, .warning)
    }

    // MARK: - Tax-tiered withdrawal order (tax-free -> capital gains -> tax-deferred)

    func testAmpleCheckingCoversSpendingBeforeTouchingStocksOr401k() {
        // Checking has a $20k liquidity floor by default (LiquiditySettings) — the
        // engine won't draw it below that. $100k balance leaves $80k truly
        // available, comfortably covering $36k/yr spending with room to spare.
        let profile = makeProfile(
            assets: [
                Asset(name: "Checking", category: .checking, balance: 100_000, annualGrowthRate: 0),
                Asset(name: "Stocks", category: .stocks, balance: 500_000, annualGrowthRate: 0.07, gainFraction: 0.5),
                Asset(name: "401k", category: .retirement401k, balance: 500_000, annualGrowthRate: 0.06)
            ],
            variableMonthlySpending: 3000
        )
        let result = ProjectionEngine.project(profile: profile)
        guard let year0 = result.yearByYear.first(where: { $0.yearIndex == 0 }) else {
            return XCTFail("expected a year 0 projection")
        }
        let checking = year0.assetSnapshots.first { $0.category == .checking }
        let stocks = year0.assetSnapshots.first { $0.category == .stocks }

        XCTAssertLessThan(checking?.endingBalance ?? 0, 100_000, "checking should be drawn down first")
        XCTAssertEqual(stocks?.netContribution ?? -1, 0, accuracy: 0.01, "stocks shouldn't be touched while checking (above its liquidity floor) alone covers spending")
    }

    // MARK: - Real estate sale & mortgage payoff

    func testRealEstateSaleTriggersMortgagePayoffInSaleYear() {
        var house = Asset(name: "House", category: .realEstate, balance: 600_000, annualGrowthRate: 0.03)
        house.mortgageBalance = 200_000
        house.mortgageYearsRemaining = 10
        let currentCalendarYear = Calendar.current.component(.year, from: Date())
        house.plannedSaleYear = currentCalendarYear + 3

        let profile = makeProfile(
            assets: [house, Asset(name: "Savings", category: .savings, balance: 200_000, annualGrowthRate: 0.02)],
            variableMonthlySpending: 2000
        )
        let result = ProjectionEngine.project(profile: profile)
        let saleYear = result.yearByYear.first { $0.yearIndex == 3 }
        let snapshot = saleYear?.assetSnapshots.first { $0.category == .realEstate }
        XCTAssertGreaterThan(snapshot?.mortgagePayoff ?? 0, 0, "mortgage should be paid off in the planned sale year")
    }

    // MARK: - Spending curve (Go-Go / Slow-Go / No-Go)

    func testSpendingCurveReducesSpendingDuringSlowGo() {
        var profile = makeProfile(
            people: [Person(name: "Test", currentAge: 70, lifeExpectancy: 95)],
            assets: [Asset(name: "Savings", category: .savings, balance: 5_000_000, annualGrowthRate: 0.02)],
            variableMonthlySpending: 5000
        )
        profile.spending.phases.useSpendingCurve = true
        profile.spending.phases.slowGoStartAge = 75
        profile.spending.phases.noGoStartAge = 85
        profile.spending.phases.slowGoReductionPercent = 20

        let result = ProjectionEngine.project(profile: profile)
        let goGoYear = result.yearByYear.first { $0.yearIndex == 4 }   // age 74, Go-Go
        let slowGoYear = result.yearByYear.first { $0.yearIndex == 6 } // age 76, Slow-Go

        guard let goGo = goGoYear, let slowGo = slowGoYear else {
            return XCTFail("expected both a Go-Go and a Slow-Go year in range")
        }
        // Slow-Go spending should be meaningfully lower even after a couple years
        // of inflation between the two sampled years.
        XCTAssertLessThan(slowGo.totalSpending, goGo.totalSpending * 1.05)
    }

    // MARK: - Fixed expenses

    func testFixedExpenseDropsOffAfterEndAge() {
        var profile = makeProfile(
            people: [Person(name: "Test", currentAge: 60, lifeExpectancy: 90)],
            assets: [Asset(name: "Savings", category: .savings, balance: 3_000_000, annualGrowthRate: 0.02)]
        )
        profile.spending.fixedExpenses = [
            FixedExpense(name: "Mortgage", monthlyAmount: 2000, endAge: 65, inflatesOverTime: false)
        ]
        let result = ProjectionEngine.project(profile: profile)
        let beforePayoff = result.yearByYear.first { $0.yearIndex == 4 } // age 64
        let afterPayoff = result.yearByYear.first { $0.yearIndex == 6 }  // age 66

        guard let before = beforePayoff, let after = afterPayoff else {
            return XCTFail("expected years on both sides of the end age")
        }
        XCTAssertGreaterThan(before.totalSpending, after.totalSpending, "spending should drop once the expense ends")
    }

    func testNonInflatingFixedExpenseStaysFlatYearOverYear() {
        var profile = makeProfile(
            people: [Person(name: "Test", currentAge: 60, lifeExpectancy: 90)],
            assets: [Asset(name: "Savings", category: .savings, balance: 3_000_000, annualGrowthRate: 0.02)]
        )
        profile.spending.fixedExpenses = [
            FixedExpense(name: "Fixed Mortgage", monthlyAmount: 1500, endAge: nil, inflatesOverTime: false)
        ]
        profile.spending.variableMonthlySpending = 0
        let result = ProjectionEngine.project(profile: profile)
        let year0 = result.yearByYear.first { $0.yearIndex == 0 }
        let year10 = result.yearByYear.first { $0.yearIndex == 10 }
        XCTAssertEqual(year0?.totalSpending ?? 0, year10?.totalSpending ?? -1, accuracy: 1.0, "a non-inflating fixed expense with no variable spending should be identical every year")
    }

    // MARK: - Spending headroom solver

    func testHeadroomSolverReturnsPositiveForHealthyPlan() {
        let profile = makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 3_000_000, annualGrowthRate: 0.02)],
            variableMonthlySpending: 2000
        )
        let adjustment = ProjectionEngine.solveMonthlySpendingAdjustment(for: profile)
        XCTAssertGreaterThan(adjustment, 0, "a well-funded plan should show positive spending headroom")
    }

    func testHeadroomSolverReturnsNegativeForStrugglingPlan() {
        let profile = makeProfile(
            assets: [Asset(name: "Savings", category: .savings, balance: 50_000, annualGrowthRate: 0.02)],
            variableMonthlySpending: 8000
        )
        let adjustment = ProjectionEngine.solveMonthlySpendingAdjustment(for: profile)
        XCTAssertLessThan(adjustment, 0, "an underfunded plan should show a required cut, not headroom")
    }

    // MARK: - Couples

    func testCoupleUsesLongestRemainingLifeExpectancy() {
        let people = [
            Person(name: "A", currentAge: 60, lifeExpectancy: 85), // 25 years remaining
            Person(name: "B", currentAge: 55, lifeExpectancy: 95)  // 40 years remaining
        ]
        let profile = makeProfile(people: people, householdType: .couple)
        XCTAssertEqual(profile.household.totalPlanYears, 40)
    }
}
