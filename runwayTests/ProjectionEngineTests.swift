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

    // MARK: - Engine fixes (Dec 2026)

    func testHomeWithoutPlannedSaleIsNotSpendable() {
        var house = Asset(name: "House", category: .realEstate, balance: 500_000, annualGrowthRate: 0.03)
        house.mortgageBalance = 400_000
        house.mortgageYearsRemaining = 20
        let profile = makeProfile(assets: [house], variableMonthlySpending: 4000)
        let result = ProjectionEngine.project(profile: profile)
        let firstYear = result.yearByYear[0]
        XCTAssertEqual(result.firstShortfallYear, 0, "a home that isn't being sold can't pay this year's bills")
        XCTAssertEqual(firstYear.assetSnapshots[0].netContribution, 0, "nothing is withdrawn from the home")
        XCTAssertLessThan(firstYear.endingBalance, 200_000, "net worth counts equity (value minus mortgage), not the gross value")
    }

    func testUnpaidGapYearsAreCarriedForwardUntilRepaid() {
        // Cash lasts about a year, then a pension starts at 55 that covers spending
        // but leaves only a small surplus: the gap must be repaid before savings rebuild.
        let pension = IncomeSource(name: "Pension", annualAmount: 60_000, startAge: 55)
        var profile = makeProfile(
            assets: [Asset(name: "Checking", category: .checking, balance: 50_000, annualGrowthRate: 0)],
            incomeSources: [pension],
            variableMonthlySpending: 4000
        )
        profile.incomeTaxSettings.applyIncomeTax = false
        profile.liquiditySettings.checkingFloor = 0
        let result = ProjectionEngine.project(profile: profile)
        let years = result.yearByYear
        let unpaidThroughGap = years.prefix(5).reduce(0.0) { $0 + $1.unmetShortfall }
        XCTAssertGreaterThan(unpaidThroughGap, 100_000)
        XCTAssertEqual(years[4].outstandingShortfall, unpaidThroughGap, accuracy: 1, "every unpaid year is still owed")
        XCTAssertEqual(years[5].endingBalance, 0, accuracy: 1, "the first surplus repays the gap instead of rebuilding savings")
        XCTAssertLessThan(years[5].outstandingShortfall, years[4].outstandingShortfall, "the debt shrinks once there's a surplus")
    }

    func testGapThatIsNeverRepaidIsNotATemporaryGap() {
        // Same gap, but the later income only just covers spending: the unpaid
        // bills are never repaid, so this can't read as a recoverable gap.
        let pension = IncomeSource(name: "Pension", annualAmount: 48_000, startAge: 55)
        var profile = makeProfile(
            people: [Person(name: "Test", currentAge: 50, lifeExpectancy: 70)],
            assets: [Asset(name: "Checking", category: .checking, balance: 50_000, annualGrowthRate: 0)],
            incomeSources: [pension],
            variableMonthlySpending: 4000
        )
        profile.spending.annualInflationRate = 0
        profile.incomeTaxSettings.applyIncomeTax = false
        profile.liquiditySettings.checkingFloor = 0
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertNotEqual(result.status, .warning)
        XCTAssertNotNil(result.yearsUntilMoneyRunsOut)
        XCTAssertFalse(result.goalMet)
    }

    func testRetirementWithdrawalIsTaxedOnTopOfOtherIncome() {
        var profile = makeProfile(
            people: [Person(name: "Test", currentAge: 65, lifeExpectancy: 85)],
            assets: [Asset(name: "401k", category: .retirement401k, balance: 2_000_000, annualGrowthRate: 0)],
            incomeSources: [IncomeSource(name: "Pension", annualAmount: 60_000, startAge: 60)],
            variableMonthlySpending: 100_000.0 / 12
        )
        profile.incomeTaxSettings.applyIncomeTax = true
        let firstYear = ProjectionEngine.project(profile: profile).yearByYear[0]
        let gross = -firstYear.assetSnapshots[0].netContribution
        let stackedTax = TaxCalculator.taxOnRetirementWithdrawal(grossWithdrawal: 60_000 + gross, isMarried: false)
        XCTAssertEqual(firstYear.totalTaxPaid, stackedTax, accuracy: 5, "pension and withdrawal share one deduction and one set of brackets")
        XCTAssertEqual(60_000 + gross - firstYear.totalTaxPaid, 100_000, accuracy: 5, "after tax, the year's spending is exactly covered")
        XCTAssertEqual(firstYear.unmetShortfall, 0, accuracy: 1)
    }

    /// Pay is entered in today's money and keeps up with prices, like spending does.
    func testIncomeAndTaxBracketsKeepUpWithPrices() {
        var profile = FinancialProfile()
        profile.household.type = .individual
        let me = Person(name: "Test", currentAge: 40, lifeExpectancy: 85)
        profile.household.people = [me]
        profile.assets = [Asset(name: "Savings", category: .savings, balance: 100_000, annualGrowthRate: 0.0)]
        profile.incomeSources = [IncomeSource(name: "Job", annualAmount: 80_000, ownerID: me.id, startAge: 40, endAge: 60)]
        profile.spending.variableMonthlySpending = 4000
        profile.spending.annualInflationRate = 0.03

        let result = ProjectionEngine.project(profile: profile)
        let first = result.yearByYear[0]
        let tenth = result.yearByYear[10]
        let factor = pow(1.03, 10.0)
        XCTAssertEqual(tenth.incomeSnapshots[0].amount, 80_000 * factor, accuracy: 1)
        // Indexed brackets: the tax grows by exactly the same factor, so take-home pay keeps its value.
        XCTAssertEqual(tenth.totalTaxPaid, first.totalTaxPaid * factor, accuracy: 5)
        XCTAssertEqual(tenth.totalIncome, first.totalIncome * factor, accuracy: 5)
    }

    // MARK: - Life events in the plan

    func testPlannedLifeEventsCountAndExploringOnesDoNot() {
        let year = Calendar.current.component(.year, from: Date())
        var profile = makeProfile(
            assets: [
                Asset(name: "Checking", category: .checking, balance: 100_000, annualGrowthRate: 0),
                Asset(name: "Savings", category: .savings, balance: 1_500_000, annualGrowthRate: 0.02)
            ],
            variableMonthlySpending: 3000
        )
        let baseline = ProjectionEngine.project(profile: profile)

        // Just exploring: a huge windfall that must not touch the plan.
        profile.lifeEventsPlan.events = [LifeEvent(name: "Lottery", icon: "🎟️", calendarYear: year + 1, oneTimeImpact: 1_000_000)]
        let exploring = ProjectionEngine.project(profile: profile)
        XCTAssertEqual(exploring.yearByYear.last!.endingBalance, baseline.yearByYear.last!.endingBalance, accuracy: 1)

        // I expect this: $1,000/mo more in fixed costs from two years out.
        profile.lifeEventsPlan.events.append(LifeEvent(name: "Care", icon: "🩺", calendarYear: year + 2, monthlyFixedCostChange: 1000, inPlan: true))
        let planned = ProjectionEngine.project(profile: profile)
        XCTAssertEqual(planned.yearByYear[1].totalSpending, baseline.yearByYear[1].totalSpending, accuracy: 1)
        XCTAssertGreaterThan(planned.yearByYear[5].totalSpending - baseline.yearByYear[5].totalSpending, 12_000)

        // Saved before this existed: loads as exploring.
        let old = try! JSONDecoder().decode(LifeEvent.self, from: Data(#"{"name":"Old","icon":"x","calendarYear":2030}"#.utf8))
        XCTAssertFalse(old.inPlan)
    }

    // MARK: - Spain

    func testSpainUsesIRPFAndUnlockedPensionPlan() {
        // IRPF on €30,000 for one person: 19% to 12,450, 24% to 20,200, 30% above, minus the
        // personal allowance credit (5,550 × 19%).
        let expected = 12_450 * 0.19 + (20_200 - 12_450) * 0.24 + (30_000 - 20_200) * 0.30 - 5_550 * 0.19
        XCTAssertEqual(TaxCalculator.incomeTax(30_000, isMarried: false, country: .spain), expected, accuracy: 1)
        // A couple is taxed as two people with half each.
        XCTAssertEqual(TaxCalculator.incomeTax(60_000, isMarried: true, country: .spain), expected * 2, accuracy: 1)

        // A plan de pensiones is not locked until 60 and has no early penalty.
        var profile = makeProfile(
            people: [Person(name: "Laurent", currentAge: 45, lifeExpectancy: 85)],
            assets: [Asset(name: "Plan de pensiones", category: .retirement401k, balance: 2_000_000, annualGrowthRate: 0.03)],
            variableMonthlySpending: 3000
        )
        XCTAssertNotNil(ProjectionEngine.project(profile: profile).firstShortfallYear)
        profile.country = .spain
        let spain = ProjectionEngine.project(profile: profile)
        XCTAssertNil(spain.firstShortfallYear)
        XCTAssertNil(spain.yearsUntilMoneyRunsOut)
    }
}
