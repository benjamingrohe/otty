import Foundation

#if DEBUG

// Test personas for Otty (debug builds only). Each one is a complete FinancialProfile, entered the
// way that person would fill in setup today. The write-up of who they are and why:
// https://claude.ai/artifact/8TQoA5XJncukqpoN2wgt97 Ages are "as of now", so the plan stays meaningful whatever the year.
// Laurent is Spanish: his numbers are euros typed into US fields, which is exactly what he'd do
// today, and exactly why his result can't be trusted yet.

nonisolated enum OttyPersona: String, CaseIterable, Identifiable {
    case benjamin, benjaminThinBridge, laurent, ana, denise, marcusJen, priya
    var id: String { rawValue }

    var title: String {
        switch self {
        case .benjamin: return "Benjamin & Sanu: retired early, bridging to 401(k) and Social Security"
        case .benjaminThinBridge: return "Benjamin & Sanu, thin bridge: cash runs short in the bridge years"
        case .laurent: return "Laurent & Marta: Spain, two kids, when is it enough?"
        case .ana: return "Ana: first job, what's possible?"
        case .denise: return "Denise: 58, single, late start"
        case .marcusJen: return "Marcus & Jen: retiring next year, drawdown plan"
        case .priya: return "Priya: self-employed, uneven income"
        }
    }

    var name: String {
        switch self {
        case .benjamin: return "Benjamin & Sanu"
        case .benjaminThinBridge: return "Benjamin & Sanu, thin bridge"
        case .laurent: return "Laurent & Marta"
        case .ana: return "Ana"
        case .denise: return "Denise"
        case .marcusJen: return "Marcus & Jen"
        case .priya: return "Priya"
        }
    }

    /// The question this person brings to Otty.
    var question: String {
        switch self {
        case .benjamin: return "47 and 53, already stopped. Can we stay stopped?"
        case .benjaminThinBridge: return "Same couple with $270k less in stocks. Is the bridge safe?"
        case .laurent: return "42, Spain, two kids. When do we have enough? (euros typed as dollars)"
        case .ana: return "24, first job. What's possible, and how do I get there?"
        case .denise: return "58, single, little saved. How long do I have to keep working?"
        case .marcusJen: return "63 and 61, stopping next year. How much can we spend?"
        case .priya: return "36, self-employed, uneven income. Can I survive a bad year?"
        }
    }

    func profile(currentYear: Int = Calendar.current.component(.year, from: Date())) -> FinancialProfile {
        switch self {
        case .benjamin: return OttyPersonas.benjamin(currentYear)
        case .benjaminThinBridge: return OttyPersonas.benjaminThinBridge(currentYear)
        case .laurent: return OttyPersonas.laurent(currentYear)
        case .ana: return OttyPersonas.ana(currentYear)
        case .denise: return OttyPersonas.denise(currentYear)
        case .marcusJen: return OttyPersonas.marcusJen(currentYear)
        case .priya: return OttyPersonas.priya(currentYear)
        }
    }
}

nonisolated enum OttyPersonas {

    static func socialSecurity(_ name: String, owner: UUID, fraMonthly: Double, claim: SocialSecurityClaimingAge = .fullRetirementAge) -> IncomeSource {
        IncomeSource(name: name, annualAmount: fraMonthly * 12 * claim.benefitMultiplier, ownerID: owner,
                     startAge: claim.rawValue, endAge: nil, incomeType: .socialSecurity,
                     socialSecurityFRAMonthlyBenefit: fraMonthly, socialSecurityClaimingAge: claim)
    }

    static func job(_ name: String, owner: UUID, annual: Double, from age: Int, to endAge: Int) -> IncomeSource {
        IncomeSource(name: name, annualAmount: annual, ownerID: owner, startAge: age, endAge: endAge)
    }

    // 1. Already retired couple. Enough in 401(k)s once they unlock, a home they could sell,
    //    savings and stocks to get them there. Question: "Can we stay stopped, and is the bridge safe?"
    static func benjamin(_ year: Int) -> FinancialProfile {
        var p = FinancialProfile()
        let ben = Person(name: "Benjamin", currentAge: 47, lifeExpectancy: 92)
        let sanu = Person(name: "Sanu", currentAge: 53, lifeExpectancy: 92)
        p.household.type = .couple
        p.household.people = [ben, sanu]
        p.assets = [
            Asset(name: "Checking", category: .checking, balance: 30_000, annualGrowthRate: 0.0),
            Asset(name: "High-yield savings", category: .savings, balance: 180_000, annualGrowthRate: 0.02),
            Asset(name: "Brokerage", category: .stocks, balance: 520_000, annualGrowthRate: 0.07, gainFraction: 0.4),
            Asset(name: "Benjamin's 401(k)", category: .retirement401k, balance: 950_000, annualGrowthRate: 0.06, ownerID: ben.id),
            Asset(name: "Sanu's 401(k)", category: .retirement401k, balance: 650_000, annualGrowthRate: 0.06, ownerID: sanu.id),
            Asset(name: "Home", category: .realEstate, balance: 850_000, annualGrowthRate: 0.03, gainFraction: 0.45),
        ]
        p.incomeSources = [
            socialSecurity("Benjamin's Social Security", owner: ben.id, fraMonthly: 2_500),
            socialSecurity("Sanu's Social Security", owner: sanu.id, fraMonthly: 2_500),
        ]
        p.spending.fixedExpenses = [
            FixedExpense(name: "Property tax & insurance", monthlyAmount: 1_100),
            FixedExpense(name: "Health insurance (until Medicare)", monthlyAmount: 1_400, endAge: 65),
            FixedExpense(name: "Utilities & phone", monthlyAmount: 450),
        ]
        p.spending.variableMonthlySpending = 4_300
        p.goal.retirementIntent = .notSure   // already stopped: no age to pick
        return p
    }

    // 1b. Same couple with a thinner bridge: cash runs short for two years before Sanu's 401(k)
    //     unlocks, and the home or an early 401(k) draw can cover it.
    static func benjaminThinBridge(_ year: Int) -> FinancialProfile {
        var p = benjamin(year)
        if let i = p.assets.firstIndex(where: { $0.category == .stocks }) { p.assets[i].balance = 250_000 }
        return p
    }

    // 2. Spain. Married, kids 6 and 8, both working, mortgage. Wants a nest egg for the kids.
    //    Question: "At what point do we have enough to stop?" Euros typed into dollar fields.
    static func laurent(_ year: Int) -> FinancialProfile {
        var p = FinancialProfile()
        let laurent = Person(name: "Laurent", currentAge: 42, lifeExpectancy: 88)
        let marta = Person(name: "Marta", currentAge: 41, lifeExpectancy: 90)
        p.household.type = .couple
        p.household.hasChildren = true
        p.household.people = [laurent, marta]
        p.assets = [
            Asset(name: "Cuenta corriente", category: .checking, balance: 15_000, annualGrowthRate: 0.0),
            Asset(name: "Savings", category: .savings, balance: 45_000, annualGrowthRate: 0.015),
            Asset(name: "Index funds (fondos indexados)", category: .stocks, balance: 110_000, annualGrowthRate: 0.06, gainFraction: 0.25),
            Asset(name: "Plan de pensiones", category: .retirement401k, balance: 38_000, annualGrowthRate: 0.05, ownerID: laurent.id),
            Asset(name: "Flat in Valencia", category: .realEstate, balance: 380_000, annualGrowthRate: 0.03, gainFraction: 0.3,
                  mortgageBalance: 170_000, mortgageYearsRemaining: 19),
        ]
        p.incomeSources = [
            job("Laurent's salary (net)", owner: laurent.id, annual: 52_000, from: 42, to: 67),
            job("Marta's salary (net)", owner: marta.id, annual: 34_000, from: 41, to: 67),
            // Spanish state pension typed as "Social Security": ~€2,000 × 14 payments ≈ €2,330/month.
            socialSecurity("Laurent's pensión", owner: laurent.id, fraMonthly: 2_330),
            socialSecurity("Marta's pensión", owner: marta.id, fraMonthly: 1_600),
        ]
        p.spending.fixedExpenses = [
            FixedExpense(name: "Mortgage", monthlyAmount: 1_050, endAge: 60, inflatesOverTime: false),
            FixedExpense(name: "School, activities, childcare", monthlyAmount: 650, endAge: 58),
            FixedExpense(name: "Comunidad, IBI, insurance", monthlyAmount: 260),
        ]
        p.spending.variableMonthlySpending = 2_700
        p.goal.goalType = .leaveInheritance
        p.goal.inheritanceAmount = 200_000
        p.goal.retirementIntent = .asSoonAsPossible
        p.incomeTaxSettings.applyIncomeTax = false  // he enters net pay; US brackets don't apply to him
        return p
    }

    // 3. Just started working, renting, a little saved. Question: "What's possible, and how do I get there?"
    static func ana(_ year: Int) -> FinancialProfile {
        var p = FinancialProfile()
        let ana = Person(name: "Ana", currentAge: 24, lifeExpectancy: 92)
        p.household.people = [ana]
        p.assets = [
            Asset(name: "Checking", category: .checking, balance: 2_500, annualGrowthRate: 0.0),
            Asset(name: "Emergency fund", category: .savings, balance: 4_000, annualGrowthRate: 0.035),
            Asset(name: "401(k)", category: .retirement401k, balance: 3_200, annualGrowthRate: 0.07),
        ]
        p.incomeSources = [
            job("Salary", owner: ana.id, annual: 58_000, from: 24, to: 67),
            socialSecurity("Social Security", owner: ana.id, fraMonthly: 2_100),
        ]
        p.spending.fixedExpenses = [
            FixedExpense(name: "Rent (shared flat)", monthlyAmount: 1_450),
            FixedExpense(name: "Student loan", monthlyAmount: 280, endAge: 33, inflatesOverTime: false),
            FixedExpense(name: "Phone, transit, subscriptions", monthlyAmount: 220),
        ]
        p.spending.variableMonthlySpending = 1_350
        p.goal.retirementIntent = .notSure
        return p
    }

    // 4. Single, 58, divorced, renting, little saved. Question: "Will I be OK? How long must I keep working?"
    static func denise(_ year: Int) -> FinancialProfile {
        var p = FinancialProfile()
        let denise = Person(name: "Denise", currentAge: 58, lifeExpectancy: 90)
        p.household.people = [denise]
        p.assets = [
            Asset(name: "Checking", category: .checking, balance: 4_000, annualGrowthRate: 0.0),
            Asset(name: "Savings", category: .savings, balance: 9_000, annualGrowthRate: 0.03),
            Asset(name: "401(k)", category: .retirement401k, balance: 85_000, annualGrowthRate: 0.05),
        ]
        p.incomeSources = [
            job("Salary", owner: denise.id, annual: 52_000, from: 58, to: 70),
            socialSecurity("Social Security", owner: denise.id, fraMonthly: 1_850),
        ]
        p.spending.fixedExpenses = [
            FixedExpense(name: "Rent", monthlyAmount: 1_400),
            FixedExpense(name: "Car payment", monthlyAmount: 320, endAge: 61, inflatesOverTime: false),
            FixedExpense(name: "Utilities, phone, insurance", monthlyAmount: 380),
        ]
        p.spending.variableMonthlySpending = 1_100
        p.goal.retirementIntent = .atAge
        p.goal.targetRetirementAge = 65
        return p
    }

    // 5. Retiring next year with plenty saved. Question: "How much can we spend, when do we claim,
    //    and what do we draw from first?"
    static func marcusJen(_ year: Int) -> FinancialProfile {
        var p = FinancialProfile()
        let marcus = Person(name: "Marcus", currentAge: 63, lifeExpectancy: 90)
        let jen = Person(name: "Jen", currentAge: 61, lifeExpectancy: 93)
        p.household.type = .couple
        p.household.people = [marcus, jen]
        p.assets = [
            Asset(name: "Checking", category: .checking, balance: 35_000, annualGrowthRate: 0.0),
            Asset(name: "Savings", category: .savings, balance: 60_000, annualGrowthRate: 0.03),
            Asset(name: "Brokerage", category: .stocks, balance: 310_000, annualGrowthRate: 0.06, gainFraction: 0.5),
            Asset(name: "Marcus's 401(k)", category: .retirement401k, balance: 980_000, annualGrowthRate: 0.055, ownerID: marcus.id),
            Asset(name: "Jen's IRA", category: .retirement401k, balance: 420_000, annualGrowthRate: 0.055, ownerID: jen.id),
            Asset(name: "Home (paid off)", category: .realEstate, balance: 650_000, annualGrowthRate: 0.03, gainFraction: 0.6),
        ]
        p.incomeSources = [
            job("Marcus's salary", owner: marcus.id, annual: 145_000, from: 63, to: 64),
            job("Jen's part-time", owner: jen.id, annual: 30_000, from: 61, to: 63),
            socialSecurity("Marcus's Social Security", owner: marcus.id, fraMonthly: 3_300),
            socialSecurity("Jen's Social Security", owner: jen.id, fraMonthly: 1_900),
        ]
        p.spending.fixedExpenses = [
            FixedExpense(name: "Property tax & insurance", monthlyAmount: 900),
            FixedExpense(name: "Health insurance (until Medicare)", monthlyAmount: 1_600, endAge: 65),
            FixedExpense(name: "Medicare premiums & supplements", monthlyAmount: 700, startAge: 66),
        ]
        p.spending.variableMonthlySpending = 6_500
        p.spending.phases.useSpendingCurve = true
        p.goal.goalType = .leaveInheritance
        p.goal.inheritanceAmount = 250_000
        p.goal.retirementIntent = .atAge
        p.goal.targetRetirementAge = 64
        return p
    }

    // 6. Self-employed designer, income swings $40k–$110k, average ~$75k. Renting.
    //    Question: "Can I survive a bad year, and could I take a year off?"
    static func priya(_ year: Int) -> FinancialProfile {
        var p = FinancialProfile()
        let priya = Person(name: "Priya", currentAge: 36, lifeExpectancy: 92)
        p.household.people = [priya]
        p.assets = [
            Asset(name: "Business checking", category: .checking, balance: 18_000, annualGrowthRate: 0.0),
            Asset(name: "Tax & buffer savings", category: .savings, balance: 32_000, annualGrowthRate: 0.035),
            Asset(name: "Brokerage", category: .stocks, balance: 24_000, annualGrowthRate: 0.07, gainFraction: 0.2),
            Asset(name: "SEP-IRA", category: .retirement401k, balance: 61_000, annualGrowthRate: 0.07),
        ]
        p.incomeSources = [
            // The app only takes one steady number: she types her average.
            job("Freelance design (average)", owner: priya.id, annual: 75_000, from: 36, to: 65),
            socialSecurity("Social Security", owner: priya.id, fraMonthly: 2_000),
        ]
        p.spending.fixedExpenses = [
            FixedExpense(name: "Rent", monthlyAmount: 1_900),
            FixedExpense(name: "Health insurance (marketplace)", monthlyAmount: 520, endAge: 64),
            FixedExpense(name: "Software, studio, phone", monthlyAmount: 300),
        ]
        p.spending.variableMonthlySpending = 1_500
        p.goal.retirementIntent = .notSure
        return p
    }
}
#endif
