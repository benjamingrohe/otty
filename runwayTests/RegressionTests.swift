import XCTest
@testable import runway

/// One test for each problem found in the December 2026 review, so none of them can come back unnoticed.
final class RegressionTests: XCTestCase {

    private let year = Calendar.current.component(.year, from: Date())

    private func makeProfile(
        age: Int = 50,
        until lifeExpectancy: Int = 85,
        assets: [Asset] = [],
        incomeSources: [IncomeSource] = [],
        monthlySpending: Double = 0
    ) -> FinancialProfile {
        var profile = FinancialProfile()
        profile.household.people = [Person(name: "Test", currentAge: age, lifeExpectancy: lifeExpectancy)]
        profile.assets = assets
        profile.incomeSources = incomeSources
        profile.spending.variableMonthlySpending = monthlySpending
        return profile
    }

    private func savings(_ balance: Double) -> Asset {
        Asset(name: "Savings", category: .savings, balance: balance, annualGrowthRate: 0.02)
    }

    // MARK: Getting older

    func testAgesAndMortgageMoveOnWithTheCalendar() {
        var profile = makeProfile(assets: [
            Asset(name: "Home", category: .realEstate, balance: 400_000, annualGrowthRate: 0.03, mortgageBalance: 100_000, mortgageYearsRemaining: 10)
        ])
        XCTAssertTrue(profile.advanceAges(to: 2026))
        XCTAssertEqual(profile.household.people[0].currentAge, 50, "The first time only records the year")

        XCTAssertTrue(profile.advanceAges(to: 2028))
        XCTAssertEqual(profile.household.people[0].currentAge, 52)
        XCTAssertEqual(profile.assets[0].mortgageYearsRemaining, 8)
        XCTAssertEqual(profile.assets[0].mortgageBalance, 80_000, accuracy: 1)
        XCTAssertFalse(profile.advanceAges(to: 2028), "Only once a year")

        profile.advanceAges(to: 2027)
        XCTAssertEqual(profile.household.people[0].currentAge, 51, "A clock that was ahead is corrected")
    }

    func testAPlanSavedByAnOlderBuildCatchesUp() {
        var profile = makeProfile()
        XCTAssertTrue(profile.advanceAges(to: 2027, enteredIn: 2026))
        XCTAssertEqual(profile.household.people[0].currentAge, 51)
    }

    // MARK: Losing data

    func testSwitchingToJustMeAndBackKeepsThePartner() {
        var household = Household()
        household.type = .couple
        let partner = Person(name: "Sam", currentAge: 48, lifeExpectancy: 91)
        household.people = [Person(name: "Test", currentAge: 50, lifeExpectancy: 85), partner]

        household.setType(.individual)
        XCTAssertEqual(household.people.count, 1)
        household.setType(.couple)
        XCTAssertEqual(household.people.last?.id, partner.id)
        XCTAssertEqual(household.people.last?.name, "Sam")
        XCTAssertEqual(household.people.last?.currentAge, 48)
    }

    private func temporaryStorage() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("otty-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func damagedFiles(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains("damaged") }
    }

    @MainActor
    func testADamagedSaveFallsBackToTheOneBefore() throws {
        let folder = try temporaryStorage()
        let first = ProfileViewModel(storageDirectory: folder)
        first.profile = makeProfile(assets: [savings(123_000)])
        first.save()
        first.save()   // the first save becomes the backup
        try Data("{ not json".utf8).write(to: folder.appendingPathComponent("state.json"))

        let second = ProfileViewModel(storageDirectory: folder)
        XCTAssertEqual(second.profile.assets.first?.balance, 123_000)
        XCTAssertEqual(second.loadProblem, .restoredFromBackup)
        XCTAssertEqual(try damagedFiles(in: folder).count, 1)

        let third = ProfileViewModel(storageDirectory: folder)
        XCTAssertEqual(third.profile.assets.first?.balance, 123_000)
        XCTAssertNil(third.loadProblem)
    }

    @MainActor
    func testUnreadableDataIsNeverOverwritten() throws {
        let folder = try temporaryStorage()
        let file = folder.appendingPathComponent("state.json")
        let damaged = Data("{ not json".utf8)
        try damaged.write(to: file)

        let viewModel = ProfileViewModel(storageDirectory: folder)
        XCTAssertEqual(viewModel.loadProblem, .unreadable)
        viewModel.loadProblem = nil   // closing the message
        viewModel.save()
        XCTAssertEqual(try Data(contentsOf: file), damaged)

        viewModel.startOverKeepingDamagedFile()
        viewModel.profile = makeProfile(assets: [savings(5_000)])
        viewModel.save()
        XCTAssertEqual(ProfileViewModel(storageDirectory: folder).profile.assets.first?.balance, 5_000)
        XCTAssertEqual(try damagedFiles(in: folder).count, 1, "The damaged file is kept")
    }

    // MARK: Life events and what-ifs

    func testAOneOffCostIsPaidInFullOrCountsAsAShortfall() {
        var profile = makeProfile(
            assets: [Asset(name: "Checking", category: .checking, balance: 5_000, annualGrowthRate: 0), savings(500_000)],
            monthlySpending: 500
        )
        let before = ProjectionEngine.project(profile: profile)
        profile.lifeEventsPlan.events = [LifeEvent(name: "New roof", icon: "🏠", calendarYear: year + 2, oneTimeImpact: -100_000, inPlan: true)]
        let after = ProjectionEngine.project(profile: profile)
        XCTAssertGreaterThan(before.endingBalance - after.endingBalance, 100_000)
        XCTAssertNil(after.firstShortfallYear)

        profile.lifeEventsPlan.events[0].oneTimeImpact = -5_000_000
        XCTAssertEqual(ProjectionEngine.project(profile: profile).firstShortfallYear, 2)
    }

    func testAnEventLastsAsLongAsItSays() {
        let event = LifeEvent(name: "College", icon: "🎓", calendarYear: year + 3, durationYears: 4, monthlyFixedCostChange: 1_000, inPlan: true)
        let applied = LifeEventProjectionAdapter.apply(events: [event], to: makeProfile(), currentYear: year)
        let expense = applied.profile.spending.fixedExpenses.last
        XCTAssertEqual(expense?.startAge, 53)
        XCTAssertEqual(expense?.endAge, 56)
    }

    func testAYearOffCostsMoneyInExactlyThatYear() {
        let job = IncomeSource(name: "Job", annualAmount: 80_000, startAge: 50, endAge: 65)
        let profile = makeProfile(assets: [savings(2_000_000)], incomeSources: [job], monthlySpending: 3_000)
        let plan = ProjectionEngine.project(profile: profile)

        var yearOff = LifeScenario(name: "Year off", startYear: year + 2, endYear: year + 2)
        let same = ScenarioRunner.run(profile: profile, scenario: yearOff).projectionResult
        XCTAssertEqual(same.endingBalance, plan.endingBalance, accuracy: 1, "A what-if that changes nothing equals the plan")

        yearOff.removedIncomeSourceIDs = [job.id]
        let result = ScenarioRunner.run(profile: profile, scenario: yearOff).projectionResult
        XCTAssertEqual(result.yearByYear.count, plan.yearByYear.count)
        XCTAssertGreaterThan(result.yearByYear[1].totalIncome, 0)
        XCTAssertEqual(result.yearByYear[2].totalIncome, 0, accuracy: 1)
        XCTAssertGreaterThan(result.yearByYear[3].totalIncome, 0)
        XCTAssertLessThan(result.endingBalance, plan.endingBalance - 50_000)
    }

    func testClaimingLaterMovesTheStartAndTheAmount() {
        var source = OttyPersonas.socialSecurity("Social Security", owner: UUID(), fraMonthly: 2_000)
        source.claim(at: .seventy)
        XCTAssertEqual(source.startAge, 70)
        XCTAssertEqual(source.annualAmount, 24_000 * SocialSecurityClaimingAge.seventy.benefitMultiplier, accuracy: 1)
    }

    func testAHomeSaleCanBeMovedOrCancelledWhereverItWasPlanned() {
        let home = Asset(name: "Home", category: .realEstate, balance: 400_000, annualGrowthRate: 0.03)
        var profile = makeProfile(assets: [home])
        XCTAssertNil(profile.plannedSaleYear(of: home.id))
        profile.lifeEventsPlan.events = [LifeEvent(name: "Sell", icon: "🏠", templateType: .sellRealEstate, calendarYear: year + 5, relatedAssetID: home.id, inPlan: true)]
        XCTAssertEqual(profile.plannedSaleYear(of: home.id), year + 5)
        profile.setSaleYear(year + 8, of: home.id)
        XCTAssertEqual(profile.plannedSaleYear(of: home.id), year + 8)
        profile.setSaleYear(nil, of: home.id)
        XCTAssertNil(profile.plannedSaleYear(of: home.id))
    }

    // MARK: The plan

    func testSavingsWithoutAnAccountAreKept() {
        let job = IncomeSource(name: "Job", annualAmount: 60_000, startAge: 30, endAge: 60)
        let profile = makeProfile(age: 30, incomeSources: [job], monthlySpending: 1_000)
        let result = ProjectionEngine.project(profile: profile)
        XCTAssertGreaterThan(result.yearByYear[5].endingBalance, 100_000)
    }

    func testAPensionKeepsComingWhenWorkStops() {
        let pension = IncomeSource(name: "Pension", annualAmount: 40_000, startAge: 50, continuesAfterRetirement: true)
        let profile = makeProfile(assets: [savings(50_000)], incomeSources: [pension], monthlySpending: 2_000)
        XCTAssertEqual(ProjectionEngine.solveEarliestRetirementAge(for: profile), 50)
    }

    func testAnEarlierGapIsNeverCalledWorking() {
        // Priya after a drop in income: cash runs short long before she stops.
        var profile = OttyPersona.priya.profile(currentYear: year)
        if let job = profile.incomeSources.firstIndex(where: { $0.incomeType == .general }) {
            profile.incomeSources[job].annualAmount = 50_000
        }
        let earliest = ProjectionEngine.solveEarliestRetirementAge(for: profile)
        let summary = PlanStateCalculator.summarize(profile: profile, currentYear: year, earliestAge: earliest)
        for way in summary.waysThrough where way.works {
            guard let age = Int(way.title.split(separator: " ").last ?? "") else { continue }
            XCTAssertNil(ProjectionEngine.evaluateRetirement(profile: profile, at: age).earlierGapAge, way.title)
        }
    }

    func testSpendingRoomNeverCreatesAGap() {
        for persona in OttyPersona.allCases {
            let profile = persona.profile(currentYear: year)
            let room = ProjectionEngine.solveMonthlySpendingAdjustment(for: profile)
            guard room > 0 else { continue }
            var spendingMore = profile
            spendingMore.spending.variableMonthlySpending += max(room - 25, 0)
            XCTAssertNil(ProjectionEngine.project(profile: spendingMore).firstShortfallYear, persona.rawValue)
        }
    }

    @MainActor
    func testEveryScreenUsesThePlanHomeDescribes() throws {
        let viewModel = ProfileViewModel(storageDirectory: try temporaryStorage())
        for persona in OttyPersona.allCases {
            let profile = persona.profile(currentYear: year)
            viewModel.profile = profile
            let earliest = ProjectionEngine.solveEarliestRetirementAge(for: profile)
            let home = PlanStateCalculator.summarize(profile: profile, currentYear: year, earliestAge: earliest)
            let age = profile.household.people[0].currentAge
            XCTAssertEqual(viewModel.result.yearsUntilMoneyRunsOut.map { age + $0 }, home.runOutAge, persona.rawValue)
            if home.runOutAge == nil {
                XCTAssertEqual(viewModel.result.endingBalance, home.leftAtEnd, accuracy: 1, persona.rawValue)
            }
        }
    }

    @MainActor
    func testChangingOneBalanceUpdatesTheChartsAtOnce() throws {
        let viewModel = ProfileViewModel(storageDirectory: try temporaryStorage())
        viewModel.profile = OttyPersona.benjamin.profile(currentYear: year)
        let before = viewModel.profileFingerprint
        // Same number of digits, so the saved text is exactly as long as it was.
        viewModel.profile.assets[2].balance = 250_000
        XCTAssertNotEqual(viewModel.profileFingerprint, before)
    }

    func testAnExpenseThatStartsLaterIsNotInThisMonthsBudget() {
        var profile = makeProfile()
        profile.spending.fixedExpenses = [
            FixedExpense(name: "Rent", monthlyAmount: 1_000),
            FixedExpense(name: "Medicare", monthlyAmount: 700, startAge: 66),
            FixedExpense(name: "Old loan", monthlyAmount: 300, endAge: 45)
        ]
        XCTAssertEqual(profile.currentMonthlyFixedCosts, 1_000)
    }

    // MARK: Can I afford this?

    private func afford(_ persona: OttyPersona, _ amount: Double) -> AffordabilityCalculator.Result {
        let profile = persona.profile(currentYear: year)
        return AffordabilityCalculator.evaluate(
            profile: profile,
            monthlyBudget: profile.currentMonthlyFixedCosts + profile.spending.variableMonthlySpending,
            purchaseAmount: amount,
            hasOngoingCost: false,
            ongoingMonthlyCost: 0
        )
    }

    func testASmallPurchaseIsAffordableForPeopleWithoutLargeSavings() {
        XCTAssertTrue(afford(.denise, 500).canAfford)
        XCTAssertTrue(afford(.ana, 300).canAfford)
        XCTAssertTrue(afford(.benjamin, 500).canAfford)
        XCTAssertFalse(afford(.denise, 12_000).canAfford)
    }

    func testTheMostTheyCanSpendIsItselfAffordable() {
        for persona in OttyPersona.allCases {
            let most = afford(persona, 1).maxAffordableWithinHorizon
            guard most > 1 else { continue }
            XCTAssertTrue(afford(persona, most - 1).canAfford, persona.rawValue)
            XCTAssertFalse(afford(persona, most + 1).canAfford, persona.rawValue)
        }
    }

    // MARK: Numbers

    func testTheStandardDeductionIsFor2026() {
        XCTAssertEqual(TaxCalculator.incomeTax(16_100, isMarried: false, country: .unitedStates), 0)
        XCTAssertEqual(TaxCalculator.incomeTax(32_200, isMarried: true, country: .unitedStates), 0)
        XCTAssertEqual(TaxCalculator.incomeTax(16_100 + 12_400, isMarried: false, country: .unitedStates), 1_240, accuracy: 0.01)
    }

    func testPercentagesAcceptACommaOrAPoint() {
        XCTAssertEqual(PercentInput.parse("5,5"), 5.5)
        XCTAssertEqual(PercentInput.parse("5.5"), 5.5)
        XCTAssertEqual(PercentInput.format(5.5, decimals: 1, locale: Locale(identifier: "es_ES")), "5,5")
        XCTAssertEqual(PercentInput.format(5.5, decimals: 1, locale: Locale(identifier: "en_US")), "5.5")
    }
}
