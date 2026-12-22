import Foundation

/// Answers a genuinely different question than the rest of the app: not
/// "does this affect my 40-year plan" (that's the What-If Explorer), but "do
/// I have the cash for this without my liquidity actually running dry in
/// the near term." Projects the money that can be used today (cash, plus
/// investments after the tax of selling them) forward using current monthly
/// cash flow, comparing the trajectory WITH this
/// purchase against WITHOUT it — a pure today-vs-today balance check can't
/// catch the case where cash flow is already draining the cushion and a
/// purchase just accelerates how soon it runs out.
struct AffordabilityCalculator {
    struct MonthlyLiquidityPoint: Identifiable {
        var id: Int { monthsFromNow }
        let monthsFromNow: Int
        let withPurchase: Double
        let withoutPurchase: Double
    }

    struct Result {
        let canAfford: Bool
        let availableLiquidityToday: Double          // what can be used today, above the cushion
        let combinedFloor: Double                     // the cushion that stays untouched
        let neededFromInvestments: Double             // the part of the purchase cash doesn't cover
        let monthlyCashFlowBefore: Double
        let monthlyCashFlowAfter: Double
        let cashFlowAlreadyNegative: Bool
        let breachesFloorImmediately: Bool           // the purchase alone exceeds today's cushion above the floor
        let monthsUntilFloorBreach: Int?              // WITH this purchase, within the horizon — nil means safe throughout
        let monthsUntilFloorBreachWithoutPurchase: Int? // for comparison — isolates what THIS purchase actually costs you
        let projectionHorizonMonths: Int
        let trajectory: [MonthlyLiquidityPoint]
        let maxAffordableWithinHorizon: Double
    }

    static let horizonMonths = 24

    static func evaluate(
        profile: FinancialProfile,
        monthlyBudget: Double,
        purchaseAmount: Double,
        hasOngoingCost: Bool,
        ongoingMonthlyCost: Double
    ) -> Result {
        // Take-home monthly cash flow — income tax-adjusted, using the same
        // bracket calculator and Social Security taxable-portion assumption
        // ProjectionEngine already uses, so this stays consistent with how
        // the rest of the app treats income.
        let referencePerson = profile.household.people.first
        let isMarried = profile.household.type == .couple
        var rawOrdinaryIncome: Double = 0
        var rawSocialSecurityIncome: Double = 0
        for source in profile.incomeSources {
            let owner = source.ownerID.flatMap { id in
                profile.household.people.first(where: { $0.id == id })
            } ?? referencePerson
            guard let owner else { continue }
            let isActive = owner.currentAge >= source.startAge && (source.endAge == nil || owner.currentAge <= source.endAge!)
            guard isActive else { continue }
            if source.incomeType == .socialSecurity {
                rawSocialSecurityIncome += source.annualAmount
            } else {
                rawOrdinaryIncome += source.annualAmount
            }
        }
        let rawAnnualIncome = rawOrdinaryIncome + rawSocialSecurityIncome
        var annualIncomeTax: Double = 0
        var annualTaxableIncome: Double = 0
        if profile.incomeTaxSettings.applyIncomeTax {
            let taxableSocialSecurity = rawSocialSecurityIncome * (profile.country.publicPensionTaxablePortion ?? profile.incomeTaxSettings.socialSecurityTaxablePortion)
            annualTaxableIncome = rawOrdinaryIncome + taxableSocialSecurity
            annualIncomeTax = TaxCalculator.taxOnRetirementWithdrawal(grossWithdrawal: annualTaxableIncome, isMarried: isMarried, country: profile.country)
        }
        let monthlyTakeHomeIncome = (rawAnnualIncome - annualIncomeTax) / 12

        let cash = profile.assets.filter { [.savings, .checking, .other].contains($0.category) }.reduce(0) { $0 + $1.balance }
        let investments = investmentsUsableToday(profile: profile, annualTaxableIncome: annualTaxableIncome)
        let liquidToday = cash + investments
        let combinedFloor = cushion(for: profile, usableToday: liquidToday, monthlyBudget: monthlyBudget)
        let availableLiquidityToday = max(liquidToday - combinedFloor, 0)

        let cashFlowBefore = monthlyTakeHomeIncome - monthlyBudget
        let addedMonthlyCost = hasOngoingCost ? ongoingMonthlyCost : 0
        let cashFlowAfter = cashFlowBefore - addedMonthlyCost
        let cashFlowAlreadyNegative = cashFlowBefore < 0

        let breachesFloorImmediately = purchaseAmount > availableLiquidityToday
        let liquidAfterPurchase = liquidToday - purchaseAmount

        // Project both trajectories forward across the same horizon, so the
        // difference between them isolates exactly what THIS purchase costs
        // — not just the pre-existing drawdown that would happen anyway.
        var trajectory: [MonthlyLiquidityPoint] = []
        var monthsUntilFloorBreach: Int? = nil
        var monthsUntilFloorBreachWithoutPurchase: Int? = nil

        for month in 0...horizonMonths {
            let withPurchase = liquidAfterPurchase + cashFlowAfter * Double(month)
            let withoutPurchase = liquidToday + cashFlowBefore * Double(month)
            trajectory.append(MonthlyLiquidityPoint(monthsFromNow: month, withPurchase: withPurchase, withoutPurchase: withoutPurchase))

            if monthsUntilFloorBreach == nil && withPurchase < combinedFloor {
                monthsUntilFloorBreach = month
            }
            if monthsUntilFloorBreachWithoutPurchase == nil && withoutPurchase < combinedFloor {
                monthsUntilFloorBreachWithoutPurchase = month
            }
        }

        // Affordable only if it doesn't breach the floor outright today, AND
        // the 24-month projection never dips below the floor either.
        let canAfford = !breachesFloorImmediately && monthsUntilFloorBreach == nil

        // The largest one-time amount that wouldn't breach the floor at any
        // point within the horizon, given the cash flow with this purchase's
        // monthly cost. Money saved later can't pay for something today, so
        // only a negative cash flow counts.
        let maxAffordableWithinHorizon = max(liquidToday + min(cashFlowAfter * Double(horizonMonths), 0) - combinedFloor, 0)

        return Result(
            canAfford: canAfford,
            availableLiquidityToday: availableLiquidityToday,
            combinedFloor: combinedFloor,
            neededFromInvestments: investments > 0 ? max(purchaseAmount - cash, 0) : 0,
            monthlyCashFlowBefore: cashFlowBefore,
            monthlyCashFlowAfter: cashFlowAfter,
            cashFlowAlreadyNegative: cashFlowAlreadyNegative,
            breachesFloorImmediately: breachesFloorImmediately,
            monthsUntilFloorBreach: monthsUntilFloorBreach,
            monthsUntilFloorBreachWithoutPurchase: monthsUntilFloorBreachWithoutPurchase,
            projectionHorizonMonths: horizonMonths,
            trajectory: trajectory,
            maxAffordableWithinHorizon: maxAffordableWithinHorizon
        )
    }

    /// What brokerage and unlocked retirement accounts would bring in after tax if sold.
    private static func investmentsUsableToday(profile: FinancialProfile, annualTaxableIncome: Double) -> Double {
        let country = profile.country
        let brokerage = profile.assets
            .filter { $0.category == .stocks }
            .reduce(0) { $0 + $1.balance * (1 - $1.gainFraction * country.capitalGainsRate) }

        let people = profile.household.people
        let unlocked = profile.assets.filter { asset in
            guard asset.category == .retirement401k else { return false }
            let owner = people.first { $0.id == asset.ownerID } ?? people.first
            return (owner?.currentAge ?? 0) >= country.retirementAccountUnlockAge
        }.reduce(0) { $0 + $1.balance }
        guard unlocked > 0 else { return brokerage }

        // Nobody empties a retirement account in one year, which would put it all in the top
        // brackets. Taxed as if it were drawn over ten years, on top of the current income.
        let yearlyDraw = unlocked / 10
        let tax = TaxCalculator.taxOnRetirementWithdrawal(
            grossWithdrawal: yearlyDraw,
            isMarried: profile.household.type == .couple,
            otherTaxableIncome: annualTaxableIncome,
            country: country
        )
        return brokerage + unlocked * (1 - tax / yearlyDraw)
    }

    /// The money that should stay untouched. Someone who set their own amounts to keep gets exactly
    /// those. The standard amounts are more than many people have in total, and would turn every
    /// purchase into a no, so otherwise it is three months of spending, or half of what they have
    /// if that is less.
    private static func cushion(for profile: FinancialProfile, usableToday: Double, monthlyBudget: Double) -> Double {
        let settings = profile.liquiditySettings
        let standard = LiquiditySettings()
        if settings.savingsFloor != standard.savingsFloor || settings.checkingFloor != standard.checkingFloor {
            return settings.savingsFloor + settings.checkingFloor
        }
        return min(monthlyBudget * 3, usableToday / 2)
    }
}
