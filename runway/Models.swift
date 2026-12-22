import Foundation

// MARK: - Household

nonisolated enum HouseholdType: String, Codable, CaseIterable, Identifiable {
    case individual = "Just Me"
    case couple = "Couple"

    var id: String { rawValue }
}

nonisolated enum RelationshipStatus: String, Codable, CaseIterable, Identifiable {
    case married = "Married"
    case domesticPartners = "Domestic Partners"
    case other = "Other"

    var id: String { rawValue }
}

nonisolated struct Person: Identifiable, Codable, Equatable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, name, currentAge, lifeExpectancy
    }

    var id: UUID = UUID()
    var name: String
    var currentAge: Int
    var lifeExpectancy: Int
}

// Tolerant decoding for Person: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension Person {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        name = try c.decode(String.self, forKey: .name)
        currentAge = try c.decode(Int.self, forKey: .currentAge)
        lifeExpectancy = try c.decode(Int.self, forKey: .lifeExpectancy)
    }
}

nonisolated struct Household: Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case type, relationshipStatus, hasChildren, people, agesAsOfYear, partnerSetAside, relationshipStatusSetAside
    }

    var type: HouseholdType = .individual
    var relationshipStatus: RelationshipStatus? = nil
    /// Whether the household has children — gates whether kid-related life
    /// event templates (e.g. college) are worth showing at all.
    var hasChildren: Bool = false
    var people: [Person] = [Person(name: "Me", currentAge: 50, lifeExpectancy: 85)]

    /// The calendar year the ages above are true for. nil = not known yet (a plan saved before
    /// this existed, or one that hasn't been saved at all). See `FinancialProfile.advanceAges`.
    var agesAsOfYear: Int? = nil

    /// The partner, kept when someone switches to "Just Me", so switching back restores them
    /// (and everything still linked to them) instead of starting over.
    var partnerSetAside: Person? = nil
    var relationshipStatusSetAside: RelationshipStatus? = nil

    /// Switches between one person and a couple without losing the partner's details.
    mutating func setType(_ newType: HouseholdType) {
        type = newType
        switch newType {
        case .individual:
            if people.count > 1 {
                partnerSetAside = people[1]
                relationshipStatusSetAside = relationshipStatus
                people = [people[0]]
            }
            relationshipStatus = nil
        case .couple:
            guard people.count < 2 else { return }
            if let partner = partnerSetAside {
                people.append(partner)
                relationshipStatus = relationshipStatusSetAside
                partnerSetAside = nil
                relationshipStatusSetAside = nil
            } else {
                people.append(Person(name: "", currentAge: 50, lifeExpectancy: 85))
            }
        }
    }

    /// Whether every person in the household has an actual, non-empty
    /// name — the onboarding wizard's Continue button should stay
    /// disabled until this is true, since a newly-added partner starts
    /// with an empty name specifically so it can't be skipped past
    /// unnoticed.
    var allPeopleNamed: Bool {
        people.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var simulationStartAge: Int {
        people.map { $0.currentAge }.min() ?? 50
    }

    var totalPlanYears: Int {
        let yearsRemaining = people.map { $0.lifeExpectancy - $0.currentAge }
        return max(yearsRemaining.max() ?? 35, 1)
    }
}

// Tolerant decoding for Household: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension Household {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decodeOrDefault(.type, default: .individual)
        relationshipStatus = try c.decodeIfPresent(RelationshipStatus.self, forKey: .relationshipStatus)
        hasChildren = try c.decodeOrDefault(.hasChildren, default: false)
        people = try c.decodeOrDefault(.people, default: [Person(name: "Me", currentAge: 50, lifeExpectancy: 85)])
        agesAsOfYear = try c.decodeIfPresent(Int.self, forKey: .agesAsOfYear)
        partnerSetAside = try c.decodeIfPresent(Person.self, forKey: .partnerSetAside)
        relationshipStatusSetAside = try c.decodeIfPresent(RelationshipStatus.self, forKey: .relationshipStatusSetAside)
    }
}

// MARK: - Liquidity Safety Settings

nonisolated struct LiquiditySettings: Codable {
    var savingsFloor: Double = 20_000
    var checkingFloor: Double = 20_000

    init() {}

    enum CodingKeys: String, CodingKey {
        case savingsFloor, checkingFloor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        savingsFloor = try container.decodeIfPresent(Double.self, forKey: .savingsFloor) ?? 20_000
        checkingFloor = try container.decodeIfPresent(Double.self, forKey: .checkingFloor) ?? 20_000
    }
}

nonisolated struct IncomeTaxSettings: Codable {
    var applyIncomeTax: Bool = true
    /// Assumed fraction of Social Security benefits subject to federal tax —
    /// the real IRS rule is a "combined income" threshold test that can land
    /// anywhere from 0% to 85%; 85% is a reasonable default for most
    /// retirees with other income sources, but this is a genuine
    /// simplification, so it's exposed as an adjustable assumption rather
    /// than computed exactly.
    var socialSecurityTaxablePortion: Double = 0.85

    init() {}

    enum CodingKeys: String, CodingKey {
        case applyIncomeTax, socialSecurityTaxablePortion
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        applyIncomeTax = try container.decodeIfPresent(Bool.self, forKey: .applyIncomeTax) ?? true
        socialSecurityTaxablePortion = try container.decodeIfPresent(Double.self, forKey: .socialSecurityTaxablePortion) ?? 0.85
    }
}

// MARK: - Asset Categories & Tax Treatment

nonisolated enum TaxTreatment {
    case taxFree
    case taxDeferred
    case taxableCapitalGains
}

nonisolated enum AssetCategory: String, Codable, CaseIterable, Identifiable {
    case savings = "Savings"
    case checking = "Checking"
    case retirement401k = "401(k)/IRA"
    case stocks = "Stocks/Brokerage"
    case realEstate = "Real Estate"
    case other = "Other"

    var id: String { rawValue }

    /// What the person sees: the retirement account takes the country's own name.
    func displayName(in country: Country) -> String {
        self == .retirement401k ? country.retirementAccountName : rawValue
    }

    var defaultGrowthRate: Double {
        switch self {
        case .savings: return 0.02
        case .checking: return 0.0
        case .retirement401k: return 0.06
        case .stocks: return 0.07
        case .realEstate: return 0.03
        case .other: return 0.02
        }
    }

    /// The "Conservative" preset for this category's growth rate picker.
    /// Checking intentionally matches defaultGrowthRate (0%) — there's no
    /// meaningfully lower rate to use as "conservative" for a checking
    /// account, so both collapse to the same value.
    var conservativeGrowthRate: Double {
        switch self {
        case .savings: return 0.01
        case .checking: return 0.0
        case .retirement401k: return 0.04
        case .stocks: return 0.05
        case .realEstate: return 0.02
        case .other: return 0.01
        }
    }

    /// The "Aggressive" preset for this category's growth rate picker.
    var aggressiveGrowthRate: Double {
        switch self {
        case .savings: return 0.03
        case .checking: return 0.01
        case .retirement401k: return 0.08
        case .stocks: return 0.09
        case .realEstate: return 0.04
        case .other: return 0.03
        }
    }

    var taxTreatment: TaxTreatment {
        switch self {
        case .savings, .checking, .realEstate, .other: return .taxFree
        case .retirement401k: return .taxDeferred
        case .stocks: return .taxableCapitalGains
        }
    }
}

// MARK: - Asset

nonisolated struct Asset: Identifiable, Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, name, category, balance, annualGrowthRate, ownerID, gainFraction, mortgageBalance, mortgageYearsRemaining, plannedSaleYear, plannedEarlyAccessYear
    }

    var id: UUID = UUID()
    var name: String
    var category: AssetCategory
    var balance: Double
    var annualGrowthRate: Double
    var ownerID: UUID? = nil
    var gainFraction: Double = 0.5

    var mortgageBalance: Double = 0
    var mortgageYearsRemaining: Int = 0
    var plannedSaleYear: Int? = nil
    /// 401(k) only: the calendar year the person has decided to start drawing it before 60
    /// (10% penalty plus tax). nil = wait until it unlocks. Set by choosing it as a gap bridge.
    var plannedEarlyAccessYear: Int? = nil
}

// Tolerant decoding for Asset: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension Asset {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(AssetCategory.self, forKey: .category)
        balance = try c.decode(Double.self, forKey: .balance)
        annualGrowthRate = try c.decode(Double.self, forKey: .annualGrowthRate)
        ownerID = try c.decodeIfPresent(UUID.self, forKey: .ownerID)
        gainFraction = try c.decodeOrDefault(.gainFraction, default: 0.5)
        mortgageBalance = try c.decodeOrDefault(.mortgageBalance, default: 0)
        mortgageYearsRemaining = try c.decodeOrDefault(.mortgageYearsRemaining, default: 0)
        plannedSaleYear = try c.decodeIfPresent(Int.self, forKey: .plannedSaleYear)
        plannedEarlyAccessYear = try c.decodeIfPresent(Int.self, forKey: .plannedEarlyAccessYear)
    }
}

// MARK: - Income Source Type & Social Security

nonisolated enum IncomeType: String, Codable, CaseIterable, Identifiable {
    case general = "General"
    case socialSecurity = "Social Security"

    var id: String { rawValue }
}

nonisolated enum SocialSecurityClaimingAge: Int, Codable, CaseIterable, Identifiable {
    case sixtyTwo = 62
    case fullRetirementAge = 67
    case seventy = 70

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .sixtyTwo: return "Age 62 (Early)"
        case .fullRetirementAge: return "Age 67 (Full Retirement Age)"
        case .seventy: return "Age 70 (Delayed)"
        }
    }

    var benefitMultiplier: Double {
        switch self {
        case .sixtyTwo: return 0.70
        case .fullRetirementAge: return 1.0
        case .seventy: return 1.24
        }
    }
}

// MARK: - Income Source

nonisolated struct IncomeSource: Identifiable, Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, name, annualAmount, ownerID, startAge, endAge, incomeType, socialSecurityFRAMonthlyBenefit, socialSecurityClaimingAge, continuesAfterRetirement
    }

    var id: UUID = UUID()
    var name: String
    var annualAmount: Double
    var ownerID: UUID? = nil
    var startAge: Int
    var endAge: Int?

    var incomeType: IncomeType = .general
    var socialSecurityFRAMonthlyBenefit: Double? = nil
    var socialSecurityClaimingAge: SocialSecurityClaimingAge? = nil
    /// Only meaningful for .general income — whether this income continues
    /// even after the person stops working (a pension already in payout,
    /// rental income, etc.) versus being work income that stops at
    /// whatever age the retirement-age solver determines. Defaults to
    /// false ("stops at retirement"), which is the right assumption for
    /// the first general source someone adds — almost always a job.
    var continuesAfterRetirement: Bool = false
}

// Tolerant decoding for IncomeSource: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension IncomeSource {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        name = try c.decode(String.self, forKey: .name)
        annualAmount = try c.decode(Double.self, forKey: .annualAmount)
        ownerID = try c.decodeIfPresent(UUID.self, forKey: .ownerID)
        startAge = try c.decode(Int.self, forKey: .startAge)
        endAge = try c.decodeIfPresent(Int.self, forKey: .endAge)
        incomeType = try c.decodeOrDefault(.incomeType, default: .general)
        socialSecurityFRAMonthlyBenefit = try c.decodeIfPresent(Double.self, forKey: .socialSecurityFRAMonthlyBenefit)
        socialSecurityClaimingAge = try c.decodeIfPresent(SocialSecurityClaimingAge.self, forKey: .socialSecurityClaimingAge)
        continuesAfterRetirement = try c.decodeOrDefault(.continuesAfterRetirement, default: false)
    }
}

// MARK: - Retirement Spending Curve ("Go-Go / Slow-Go / No-Go")

nonisolated struct SpendingPhases: Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case useSpendingCurve, slowGoStartAge, noGoStartAge, slowGoReductionPercent, noGoReductionPercent, lateLifeHealthcareBumpPercent
    }

    var useSpendingCurve: Bool = false
    var slowGoStartAge: Int = 75    // Go-Go phase ends here, Slow-Go begins
    var noGoStartAge: Int = 85      // Slow-Go phase ends here, No-Go begins
    var slowGoReductionPercent: Double = 15   // % reduced from baseline during Slow-Go
    var noGoReductionPercent: Double = 30     // % reduced from baseline during No-Go
    var lateLifeHealthcareBumpPercent: Double = 0 // optional % added back during No-Go
}

// Tolerant decoding for SpendingPhases: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension SpendingPhases {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        useSpendingCurve = try c.decodeOrDefault(.useSpendingCurve, default: false)
        slowGoStartAge = try c.decodeOrDefault(.slowGoStartAge, default: 75)
        noGoStartAge = try c.decodeOrDefault(.noGoStartAge, default: 85)
        slowGoReductionPercent = try c.decodeOrDefault(.slowGoReductionPercent, default: 15)
        noGoReductionPercent = try c.decodeOrDefault(.noGoReductionPercent, default: 30)
        lateLifeHealthcareBumpPercent = try c.decodeOrDefault(.lateLifeHealthcareBumpPercent, default: 0)
    }
}

// MARK: - Fixed Expenses

nonisolated struct FixedExpense: Identifiable, Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, name, monthlyAmount, startAge, endAge, inflatesOverTime
    }

    var id: UUID = UUID()
    var name: String
    var monthlyAmount: Double
    var startAge: Int? = nil        // nil = active from the very start of the plan (existing behavior, unchanged); set = doesn't begin until this age
    var endAge: Int? = nil          // nil = continues for life; set = drops off at this age (e.g. mortgage payoff)
    var inflatesOverTime: Bool = true // rent/utilities typically rise with inflation; a fixed-rate mortgage payment usually doesn't
}

// Tolerant decoding for FixedExpense: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension FixedExpense {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        name = try c.decode(String.self, forKey: .name)
        monthlyAmount = try c.decode(Double.self, forKey: .monthlyAmount)
        startAge = try c.decodeIfPresent(Int.self, forKey: .startAge)
        endAge = try c.decodeIfPresent(Int.self, forKey: .endAge)
        inflatesOverTime = try c.decodeOrDefault(.inflatesOverTime, default: true)
    }
}

// MARK: - Spending Profile

nonisolated struct SpendingProfile: Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case fixedExpenses, variableMonthlySpending, annualInflationRate, phases
    }

    var fixedExpenses: [FixedExpense] = []
    var variableMonthlySpending: Double = 0
    var annualInflationRate: Double = 0.03
    var phases: SpendingPhases = SpendingPhases()

    /// Total current annual spending — fixed expenses (at today's rate) plus variable.
    /// This is what the rest of the app (budget displays, the projection engine's
    /// starting point) reads; the year-by-year breakdown of which fixed expenses
    /// inflate or drop off happens inside ProjectionEngine.
    var currentAnnualSpending: Double {
        let fixedAnnual = fixedExpenses.reduce(0) { $0 + $1.monthlyAmount * 12 }
        return fixedAnnual + variableMonthlySpending * 12
    }
}

// Tolerant decoding for SpendingProfile: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension SpendingProfile {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fixedExpenses = try c.decodeOrDefault(.fixedExpenses, default: [])
        variableMonthlySpending = try c.decodeOrDefault(.variableMonthlySpending, default: 0)
        annualInflationRate = try c.decodeOrDefault(.annualInflationRate, default: 0.03)
        phases = try c.decodeOrDefault(.phases, default: SpendingPhases())
    }
}

// MARK: - Retirement Goal

nonisolated enum GoalType: String, Codable, CaseIterable, Identifiable {
    case zeroAtDeath = "Spend it all"
    case leaveInheritance = "Leave inheritance"

    var id: String { rawValue }
}

/// When the person wants to stop working — the question the Home card is answered against.
/// Raw values are stable identifiers, NOT display text, because these are saved to disk: reworded
/// labels must never make an old file undecodable.
nonisolated enum RetirementIntent: String, Codable, CaseIterable, Identifiable {
    case asSoonAsPossible
    case atAge
    case notSure

    var id: String { rawValue }

    var title: String {
        switch self {
        case .asSoonAsPossible: return "As soon as I can"
        case .atAge: return "At a specific age"
        case .notSure: return "Not sure yet"
        }
    }

    var subtitle: String {
        switch self {
        case .asSoonAsPossible: return "Show me the earliest age my plan supports."
        case .atAge: return "Tell me whether my plan works for the age I have in mind."
        case .notSure: return "Show me how my plan looks at different ages."
        }
    }
}

nonisolated struct RetirementGoal: Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case goalType, inheritanceAmount, retirementIntent, targetRetirementAge
    }

    var goalType: GoalType = .zeroAtDeath
    var inheritanceAmount: Double = 0

    /// nil means NEVER ASKED — anyone who finished setup before this question existed. That is
    /// deliberately different from `.notSure`, which is an answer: nil is what triggers the one-time
    /// prompt for existing users.
    var retirementIntent: RetirementIntent? = nil

    /// Only meaningful when `retirementIntent == .atAge`. Measured against the FIRST person in the
    /// household; a partner's work income stays as entered.
    var targetRetirementAge: Int? = nil

    /// The age the person chose to stop working — only when they chose a specific one.
    var statedTargetAge: Int? {
        retirementIntent == .atAge ? targetRetirementAge : nil
    }
}

// Tolerant decoding for RetirementGoal: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension RetirementGoal {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goalType = try c.decodeOrDefault(.goalType, default: .zeroAtDeath)
        inheritanceAmount = try c.decodeOrDefault(.inheritanceAmount, default: 0)
        // `try?` on purpose: a value this build doesn't recognise (say, written by a LATER version)
        // should read as "never asked" rather than make the whole file undecodable.
        retirementIntent = try? c.decodeIfPresent(RetirementIntent.self, forKey: .retirementIntent)
        targetRetirementAge = try c.decodeIfPresent(Int.self, forKey: .targetRetirementAge)
    }
}

// MARK: - The full user profile, bundling everything together

// MARK: - Monthly Spending History

nonisolated struct MonthlySpendingRecord: Codable, Identifiable {
    var id: String { monthKey }
    var monthKey: String  // "yyyy-MM"
    var amount: Double

    /// Human-readable label, e.g. "August 2026".
    var displayLabel: String {
        let inFormatter = DateFormatter()
        inFormatter.dateFormat = "yyyy-MM"
        guard let date = inFormatter.date(from: monthKey) else { return monthKey }
        let outFormatter = DateFormatter()
        outFormatter.dateFormat = "MMMM yyyy"
        return outFormatter.string(from: date)
    }
}

nonisolated struct FinancialProfile: Codable {
    var household: Household = Household()
    var assets: [Asset] = []
    var incomeSources: [IncomeSource] = []
    var spending: SpendingProfile = SpendingProfile()
    var goal: RetirementGoal = RetirementGoal()
    var liquiditySettings: LiquiditySettings = LiquiditySettings()
    var incomeTaxSettings: IncomeTaxSettings = IncomeTaxSettings()
    var savedLifeScenarios: [LifeScenario] = []
    var lifeEventsPlan: LifeEventsPlan = LifeEventsPlan()
    /// Where the person lives: currency, tax and pension rules. Older saves load as United States.
    var country: Country = .unitedStates

    var totalAssets: Double {
        assets.reduce(0) { $0 + $1.balance }
    }

    /// Equity-adjusted total — for real estate this is balance MINUS
    /// mortgageBalance, not the raw property value. totalAssets above sums
    /// raw balance, which for real estate is gross market value before the
    /// mortgage — a real mismatch from what the projection engine actually
    /// treats as net worth (equity). This is the correct figure for any
    /// user-facing "total assets" or "net worth" display; totalAssets should
    /// only be used where the raw, non-equity-adjusted figure is genuinely
    /// what's wanted.
    var totalEquity: Double {
        assets.reduce(0) { total, asset in
            total + (asset.category == .realEstate ? max(asset.balance - asset.mortgageBalance, 0) : asset.balance)
        }
    }

    func ownerName(for id: UUID?) -> String {
        guard let id, let person = household.people.first(where: { $0.id == id }) else {
            return "Joint"
        }
        return person.name
    }

    // Explicit no-argument initializer — adding the custom decoder below
    // suppresses Swift's automatically-synthesized memberwise initializer,
    // and FinancialProfile() is used elsewhere as a plain "blank profile"
    // constructor.
    init() {}

    // Custom decoder: every field is decoded via decodeIfPresent with a
    // fallback to its own default, exactly like PersistedAppState already
    // does. THIS IS THE FIX for a real bug: adding incomeTaxSettings without
    // this protection broke decoding of every previously-saved
    // FinancialProfile that predated it — including every nested profile
    // inside SavedScenario, since Swift's synthesized Decodable throws on a
    // missing key for a non-optional property regardless of whether it has
    // a default value (default values only help in-code construction, not
    // JSON decoding). One bad array element fails the WHOLE array decode,
    // which is why this wiped saved scenarios specifically. Every future
    // field added to this struct MUST be added here too, using the same
    // decodeIfPresent pattern, or this will happen again.
    enum CodingKeys: String, CodingKey {
        case household, assets, incomeSources, spending, goal, liquiditySettings, incomeTaxSettings, savedLifeScenarios, lifeEventsPlan, country
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        household = try container.decodeIfPresent(Household.self, forKey: .household) ?? Household()
        assets = try container.decodeIfPresent([Asset].self, forKey: .assets) ?? []
        incomeSources = try container.decodeIfPresent([IncomeSource].self, forKey: .incomeSources) ?? []
        spending = try container.decodeIfPresent(SpendingProfile.self, forKey: .spending) ?? SpendingProfile()
        goal = try container.decodeIfPresent(RetirementGoal.self, forKey: .goal) ?? RetirementGoal()
        liquiditySettings = try container.decodeIfPresent(LiquiditySettings.self, forKey: .liquiditySettings) ?? LiquiditySettings()
        incomeTaxSettings = try container.decodeIfPresent(IncomeTaxSettings.self, forKey: .incomeTaxSettings) ?? IncomeTaxSettings()
        savedLifeScenarios = try container.decodeIfPresent([LifeScenario].self, forKey: .savedLifeScenarios) ?? []
        lifeEventsPlan = try container.decodeIfPresent(LifeEventsPlan.self, forKey: .lifeEventsPlan) ?? LifeEventsPlan()
        country = (try? container.decodeIfPresent(Country.self, forKey: .country)) ?? .unitedStates
    }
}

// MARK: - Moving on with the calendar

nonisolated extension FinancialProfile {
    /// Brings the ages (and the years left on a mortgage) up to `year`. Ages are entered once, in
    /// setup, so without this a plan would show someone at 47 forever.
    ///
    /// `enteredIn` is only used for a plan that doesn't know which year its ages belong to: the
    /// year it was last saved. Returns true when anything changed.
    @discardableResult
    mutating func advanceAges(to year: Int, enteredIn fallbackYear: Int? = nil) -> Bool {
        let asOf = household.agesAsOfYear ?? min(fallbackYear ?? year, year)
        let years = year - asOf
        guard years != 0 || household.agesAsOfYear == nil else { return false }
        household.agesAsOfYear = year
        guard years != 0 else { return true }

        // `years` is negative if the device's clock was ahead and has been set right again.
        func moved(_ person: Person) -> Person {
            var person = person
            person.currentAge = max(person.currentAge + years, 0)
            person.lifeExpectancy = max(person.lifeExpectancy, person.currentAge)
            return person
        }
        household.people = household.people.map(moved)
        household.partnerSetAside = household.partnerSetAside.map(moved)

        // The projection pays a mortgage off in equal yearly steps from today, so the balance and
        // the years left move on together.
        for i in assets.indices where assets[i].mortgageBalance > 0 && assets[i].mortgageYearsRemaining > 0 {
            let before = assets[i].mortgageYearsRemaining
            let left = max(before - years, 0)
            assets[i].mortgageBalance *= Double(left) / Double(before)
            assets[i].mortgageYearsRemaining = left
        }
        return true
    }
}

// MARK: - Life Scenarios

/// A named, saveable "what if I changed my life" scenario — e.g. moving
/// somewhere new, a career break, a temporary income change. Distinct from
/// the quick, unsaved What-If Explorer levers: this bundles a spending
/// change and any number of income changes together, starting at a specific
/// future year and optionally reverting to normal at an end year.
nonisolated struct LifeScenario: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var createdDate: Date = Date()
    var startYear: Int                              // absolute calendar year the change begins
    var endYear: Int? = nil                          // nil = permanent; otherwise reverts to normal after this year

    // Existing fixed expenses — each either turned off entirely, or replaced
    // with a new monthly amount. Absent from both = unchanged. Keyed by the
    // real FixedExpense's own id.
    var removedFixedExpenseIDs: Set<UUID> = []
    var fixedExpenseOverrides: [UUID: Double] = [:]

    // Existing income sources — same toggle-off-or-replace pattern, keyed by
    // the real IncomeSource's own id.
    var removedIncomeSourceIDs: Set<UUID> = []
    var incomeSourceOverrides: [UUID: Double] = [:]

    var newMonthlyVariableSpending: Double? = nil    // nil = no change to variable spending
    var newIncomeSources: [ScenarioIncomeAdjustment] = []  // brand new income streams that don't exist in the real plan

    /// Whether the changes apply in this calendar year. The end year is included: a what-if for
    /// "2028 to 2030" covers all of 2030.
    func isActive(in year: Int) -> Bool {
        year >= startYear && (endYear.map { year <= max($0, startYear) } ?? true)
    }

    init(
        id: UUID = UUID(),
        name: String,
        createdDate: Date = Date(),
        startYear: Int,
        endYear: Int? = nil,
        removedFixedExpenseIDs: Set<UUID> = [],
        fixedExpenseOverrides: [UUID: Double] = [:],
        removedIncomeSourceIDs: Set<UUID> = [],
        incomeSourceOverrides: [UUID: Double] = [:],
        newMonthlyVariableSpending: Double? = nil,
        newIncomeSources: [ScenarioIncomeAdjustment] = []
    ) {
        self.id = id
        self.name = name
        self.createdDate = createdDate
        self.startYear = startYear
        self.endYear = endYear
        self.removedFixedExpenseIDs = removedFixedExpenseIDs
        self.fixedExpenseOverrides = fixedExpenseOverrides
        self.removedIncomeSourceIDs = removedIncomeSourceIDs
        self.incomeSourceOverrides = incomeSourceOverrides
        self.newMonthlyVariableSpending = newMonthlyVariableSpending
        self.newIncomeSources = newIncomeSources
    }

    enum CodingKeys: String, CodingKey {
        case id, name, createdDate, startYear, endYear
        case removedFixedExpenseIDs, fixedExpenseOverrides
        case removedIncomeSourceIDs, incomeSourceOverrides
        case newMonthlyVariableSpending, newIncomeSources
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Scenario"
        createdDate = try container.decodeIfPresent(Date.self, forKey: .createdDate) ?? Date()
        startYear = try container.decodeIfPresent(Int.self, forKey: .startYear) ?? Calendar.current.component(.year, from: Date())
        endYear = try container.decodeIfPresent(Int.self, forKey: .endYear)
        removedFixedExpenseIDs = try container.decodeIfPresent(Set<UUID>.self, forKey: .removedFixedExpenseIDs) ?? []
        fixedExpenseOverrides = try container.decodeIfPresent([UUID: Double].self, forKey: .fixedExpenseOverrides) ?? [:]
        removedIncomeSourceIDs = try container.decodeIfPresent(Set<UUID>.self, forKey: .removedIncomeSourceIDs) ?? []
        incomeSourceOverrides = try container.decodeIfPresent([UUID: Double].self, forKey: .incomeSourceOverrides) ?? [:]
        newMonthlyVariableSpending = try container.decodeIfPresent(Double.self, forKey: .newMonthlyVariableSpending)
        newIncomeSources = try container.decodeIfPresent([ScenarioIncomeAdjustment].self, forKey: .newIncomeSources) ?? []
    }
}

/// A brand new income stream that doesn't exist in the real plan — e.g. a
/// remote freelance gig picked up during a scenario. Always a positive
/// amount; a reduction to EXISTING income is expressed instead via
/// LifeScenario's removedIncomeSourceIDs/incomeSourceOverrides, since that's
/// a change to something real, not a new stream.
nonisolated struct ScenarioIncomeAdjustment: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var label: String
    var annualAmount: Double

    init(id: UUID = UUID(), label: String, annualAmount: Double) {
        self.id = id
        self.label = label
        self.annualAmount = annualAmount
    }

    enum CodingKeys: String, CodingKey {
        case id, label, annualAmount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? "Income change"
        annualAmount = try container.decodeIfPresent(Double.self, forKey: .annualAmount) ?? 0
    }
}

// MARK: - Saved Scenario (debug tool)

/// A named snapshot of the full financial profile, so test scenarios can be
/// restored later — including after using "Restart Onboarding" to wipe everything.
nonisolated struct SavedScenario: Identifiable, Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, name, savedDate, profile
    }

    var id: UUID = UUID()
    var name: String
    var savedDate: Date = Date()
    var profile: FinancialProfile
}

// Tolerant decoding for SavedScenario: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension SavedScenario {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        name = try c.decode(String.self, forKey: .name)
        savedDate = try c.decodeOrDefault(.savedDate, default: Date())
        profile = try c.decode(FinancialProfile.self, forKey: .profile)
    }
}

// MARK: - Projection Snapshot (month-over-month history)

/// A lightweight record of how the plan's outlook looked at the time of a
/// particular monthly check-in — lets the person see how their projection has
/// trended over time, not just what it looks like right now.
nonisolated struct ProjectionSnapshot: Identifiable, Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, monthKey, date, status, projectedEndingBalance, yearsUntilMoneyRunsOut, firstShortfallYear, totalAssetValue
    }

    var id: UUID = UUID()
    var monthKey: String       // "yyyy-MM"
    var date: Date = Date()
    var status: RunwayStatus
    var projectedEndingBalance: Double
    var yearsUntilMoneyRunsOut: Int?   // permanent run-out, relative to that month
    var firstShortfallYear: Int?
    var totalAssetValue: Double
}

// Tolerant decoding for ProjectionSnapshot: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension ProjectionSnapshot {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        monthKey = try c.decode(String.self, forKey: .monthKey)
        date = try c.decodeOrDefault(.date, default: Date())
        status = try c.decode(RunwayStatus.self, forKey: .status)
        projectedEndingBalance = try c.decode(Double.self, forKey: .projectedEndingBalance)
        yearsUntilMoneyRunsOut = try c.decodeIfPresent(Int.self, forKey: .yearsUntilMoneyRunsOut)
        firstShortfallYear = try c.decodeIfPresent(Int.self, forKey: .firstShortfallYear)
        totalAssetValue = try c.decodeOrDefault(.totalAssetValue, default: 0)
    }
}

// MARK: - Per-Asset History (month-over-month, per check-in)

/// One asset's recorded balance at the time of a particular check-in — logged
/// every time a check-in completes, for every asset, regardless of whether its
/// delta that month was zero. Lets the growth-check tip compare an asset's
/// ACTUAL observed trajectory against the growth rate the plan assumes for it,
/// rather than just trusting the assumption blindly forever.
nonisolated struct AssetHistoryEntry: Identifiable, Codable {
    // Explicit keys so the tolerant init(from:) can live in an extension below.
    enum CodingKeys: String, CodingKey {
        case id, assetID, monthKey, balance
    }

    var id: UUID = UUID()
    var assetID: UUID
    var monthKey: String   // "yyyy-MM"
    var balance: Double    // this asset's balance as of this check-in (post-delta)
}

// Tolerant decoding for AssetHistoryEntry: written as an extension (not in the struct body) so the
// memberwise initializer keeps working. Fields with a declared default, and optionals, may be
// absent from data saved by an older build; required fields still must be present.
nonisolated extension AssetHistoryEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeOrDefault(.id, default: UUID())
        assetID = try c.decode(UUID.self, forKey: .assetID)
        monthKey = try c.decode(String.self, forKey: .monthKey)
        balance = try c.decode(Double.self, forKey: .balance)
    }
}

// MARK: - Life Events (draggable timeline)

/// The pre-built template a life event was created from — drives its
/// default icon/name and which monetary fields get a sensible non-zero
/// starting value when first created. .custom starts with everything at
/// "no change," letting the person pick freely.
nonisolated enum LifeEventTemplateType: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case move
    case kidsCollege
    case sellRealEstate
    case newBusiness
    case healthEvent
    case inheritance
    case custom

    var displayName: String {
        switch self {
        case .move: return "Move"
        case .kidsCollege: return "Kid's College"
        case .sellRealEstate: return "Sell Real Estate"
        case .newBusiness: return "New Business"
        case .healthEvent: return "Health Event"
        case .inheritance: return "Inheritance"
        case .custom: return "Custom Event"
        }
    }

    var defaultIcon: String {
        switch self {
        case .move: return "🏡"
        case .kidsCollege: return "🎓"
        case .sellRealEstate: return "🏠"
        case .newBusiness: return "🚀"
        case .healthEvent: return "🏥"
        case .inheritance: return "🎁"
        case .custom: return "📌"
        }
    }

    /// Whether this template's fixed-cost/variable-spending/income rows
    /// are worth showing at all. Inheritance is purely a one-time windfall
    /// with no ongoing component, so those rows would just be permanent
    /// "no change" clutter for it.
    var allowsOngoingChanges: Bool {
        switch self {
        case .inheritance: return false
        default: return true
        }
    }

    /// Whether the duration control is worth showing. Inheritance has
    /// nothing ongoing to have a duration in the first place.
    var allowsDuration: Bool {
        switch self {
        case .inheritance: return false
        default: return true
        }
    }

    /// Whether this template's one-time-impact amount can be negative.
    /// Inheritance is, definitionally, money coming in — never a cost.
    /// Whether this template's fixed-cost/variable-spending fields should
    /// show the actual, editable NEW monthly amount (pre-filled from
    /// what's already entered in onboarding) rather than a signed
    /// delta. Only Move: rent/mortgage and day-to-day spending both have
    /// a single, well-defined "current value" to anchor against and edit
    /// directly, unlike an added cost (college) which is more naturally
    /// expressed as an addition. Income keeps the delta form even for
    /// Move, since there's no single clean "current income" figure the
    /// same way (it can be split across several sources).
    var usesAbsoluteOngoingValues: Bool {
        switch self {
        case .move: return true
        default: return false
        }
    }

    var oneTimeImpactSign: LifeEventAmountSign {
        switch self {
        case .inheritance: return .positiveOnly
        default: return .any
        }
    }
}

/// Whether a monetary field on a life event can go either way, or is
/// constrained to one direction by what the template actually represents.
nonisolated enum LifeEventAmountSign {
    case any
    case positiveOnly
}

/// A single hypothetical life event placed on the life-events timeline —
/// e.g. moving, a kid starting college, a health event. Distinct from
/// LifeScenario: a LifeScenario is one saved what-if bundle applied as a
/// whole at a single point, while a LifeEvent is one visual, draggable
/// marker meant to be freely combined with any number of others on the
/// same timeline, each with its own year and duration.
nonisolated struct LifeEvent: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var icon: String
    var templateType: LifeEventTemplateType = .custom
    var calendarYear: Int          // the year this event is placed at
    /// Duration of the ONGOING changes (fixed cost/variable spending/income),
    /// in years starting from calendarYear. nil = indefinite/permanent —
    /// e.g. a move's rent change usually never reverts. The one-time
    /// impact always applies just once regardless of this value.
    var durationYears: Int? = nil

    // Monetary impact — every lever defaults to "no change" so any event
    // type can freely use any of them, not just the ones its template
    // pre-fills.
    var oneTimeImpact: Double = 0                  // applied once, in calendarYear
    var monthlyFixedCostChange: Double = 0         // applied each month, for durationYears
    var monthlyVariableSpendingChange: Double = 0  // applied each month, for durationYears
    var monthlyIncomeChange: Double = 0            // applied each month, for durationYears

    /// The specific asset this event is about, when it's tied to one — a
    /// .sellRealEstate event needs this to know which property's equity to
    /// pre-fill and describe, when the person owns more than one.
    var relatedAssetID: UUID? = nil

    var notes: String = ""

    /// true = "I expect this": part of the person's real plan, so Home, the plan
    /// state and every projection include it. false = "Just exploring": only
    /// shown as a what-if. Events saved before this existed load as exploring.
    var inPlan: Bool = false

    init(
        id: UUID = UUID(),
        name: String,
        icon: String,
        templateType: LifeEventTemplateType = .custom,
        calendarYear: Int,
        durationYears: Int? = nil,
        oneTimeImpact: Double = 0,
        monthlyFixedCostChange: Double = 0,
        monthlyVariableSpendingChange: Double = 0,
        monthlyIncomeChange: Double = 0,
        relatedAssetID: UUID? = nil,
        notes: String = "",
        inPlan: Bool = false
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.templateType = templateType
        self.calendarYear = calendarYear
        self.durationYears = durationYears
        self.oneTimeImpact = oneTimeImpact
        self.monthlyFixedCostChange = monthlyFixedCostChange
        self.monthlyVariableSpendingChange = monthlyVariableSpendingChange
        self.monthlyIncomeChange = monthlyIncomeChange
        self.relatedAssetID = relatedAssetID
        self.notes = notes
        self.inPlan = inPlan
    }

    // Same explicit decodeIfPresent pattern as LifeScenario — this struct
    // lives inside an array (LifeEventsPlan.events) inside FinancialProfile,
    // so one bad or missing key on one element must not fail the whole
    // decode. See FinancialProfile's own decoder comment for the full story.
    enum CodingKeys: String, CodingKey {
        case id, name, icon, templateType, calendarYear, durationYears
        case oneTimeImpact, monthlyFixedCostChange, monthlyVariableSpendingChange, monthlyIncomeChange
        case relatedAssetID, notes, inPlan
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Life Event"
        icon = try container.decodeIfPresent(String.self, forKey: .icon) ?? "📌"
        templateType = try container.decodeIfPresent(LifeEventTemplateType.self, forKey: .templateType) ?? .custom
        calendarYear = try container.decodeIfPresent(Int.self, forKey: .calendarYear) ?? Calendar.current.component(.year, from: Date())
        durationYears = try container.decodeIfPresent(Int.self, forKey: .durationYears)
        oneTimeImpact = try container.decodeIfPresent(Double.self, forKey: .oneTimeImpact) ?? 0
        monthlyFixedCostChange = try container.decodeIfPresent(Double.self, forKey: .monthlyFixedCostChange) ?? 0
        monthlyVariableSpendingChange = try container.decodeIfPresent(Double.self, forKey: .monthlyVariableSpendingChange) ?? 0
        monthlyIncomeChange = try container.decodeIfPresent(Double.self, forKey: .monthlyIncomeChange) ?? 0
        relatedAssetID = try container.decodeIfPresent(UUID.self, forKey: .relatedAssetID)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        inPlan = try container.decodeIfPresent(Bool.self, forKey: .inPlan) ?? false
    }
}

/// The container for everything on the life-events timeline: the placed
/// events themselves, plus the person's own draggable retirement TARGET —
/// kept separate from LifeEvent since a retirement target carries no
/// monetary fields of its own, just a year to compare against the solver's
/// own computed answer.
nonisolated struct LifeEventsPlan: Codable, Hashable {
    var events: [LifeEvent] = []
    var desiredRetirementYear: Int? = nil

    init(events: [LifeEvent] = [], desiredRetirementYear: Int? = nil) {
        self.events = events
        self.desiredRetirementYear = desiredRetirementYear
    }

    enum CodingKeys: String, CodingKey {
        case events, desiredRetirementYear
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        events = try container.decodeIfPresent([LifeEvent].self, forKey: .events) ?? []
        desiredRetirementYear = try container.decodeIfPresent(Int.self, forKey: .desiredRetirementYear)
    }
}


// MARK: - Tolerant decoding helper

nonisolated extension KeyedDecodingContainer {
    /// Decodes `key` if it is present, and returns `fallback` if it is absent (or null).
    ///
    /// Swift's synthesized Decodable does NOT fall back to a property's declared default when its
    /// key is missing — only optionals are tolerated — so any non-optional field added in a later
    /// version makes data saved by an earlier version fail to decode, which looks to the person like
    /// their account and data vanished. A present-but-wrong value still throws: that is genuine
    /// corruption, not an old file.
    func decodeOrDefault<T: Decodable>(_ key: Key, default fallback: @autoclosure () -> T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback()
    }
}


// MARK: - Plan helpers

nonisolated extension FinancialProfile {
    /// Fixed expenses being paid right now, at today's rates. One that starts later (or has ended)
    /// isn't part of this month's budget.
    var currentMonthlyFixedCosts: Double {
        let age = household.people.first?.currentAge ?? household.simulationStartAge
        return spending.fixedExpenses
            .filter { ($0.startAge ?? age) <= age && age <= ($0.endAge ?? age) }
            .reduce(0) { $0 + $1.monthlyAmount }
    }

    /// The year the plan sells a home, whether that was set on the home itself or as an expected
    /// life event (which wins, as in the projection). nil = the plan keeps it.
    func plannedSaleYear(of assetID: UUID) -> Int? {
        lifeEventsPlan.events.last { $0.inPlan && $0.templateType == .sellRealEstate && $0.relatedAssetID == assetID }?.calendarYear
            ?? assets.first { $0.id == assetID }?.plannedSaleYear
    }

    /// Sells a home in `year`, or keeps it (nil), whatever the plan said before.
    mutating func setSaleYear(_ year: Int?, of assetID: UUID) {
        for i in lifeEventsPlan.events.indices
        where lifeEventsPlan.events[i].templateType == .sellRealEstate && lifeEventsPlan.events[i].relatedAssetID == assetID {
            lifeEventsPlan.events[i].inPlan = false
        }
        if let i = assets.firstIndex(where: { $0.id == assetID }) { assets[i].plannedSaleYear = year }
    }
}

nonisolated extension IncomeSource {
    /// Social Security claimed at another age: a different amount, and from a different age.
    mutating func claim(at age: SocialSecurityClaimingAge) {
        guard incomeType == .socialSecurity, let fullBenefit = socialSecurityFRAMonthlyBenefit else { return }
        annualAmount = fullBenefit * age.benefitMultiplier * 12
        startAge = age.rawValue
        socialSecurityClaimingAge = age
    }
}

// MARK: - Retirement target helpers

nonisolated extension Household {
    /// Ages someone could sensibly choose to stop working: from today (the first person's age — the
    /// retirement target is measured against them) up to a year before their plan ends, capped at 80.
    var retirementAgeRange: ClosedRange<Int> {
        let age = people.first?.currentAge ?? simulationStartAge
        let end = people.first?.lifeExpectancy ?? 85
        return age...max(age, min(end - 1, 80))
    }
}
