import Foundation

/// Answers a genuinely different question than the rest of the app: not
/// "does this affect my 40-year plan" (that's the What-If Explorer), but "do
/// I have the cash for this without my liquidity actually running dry in
/// the near term." Projects liquid assets (savings + checking) forward
/// using current monthly cash flow, comparing the trajectory WITH this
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
        let availableLiquidityToday: Double
        let combinedFloor: Double
        let monthlyCashFlowBefore: Double
        let monthlyCashFlowAfter: Double
        let cashFlowAlreadyNegative: Bool
        let breachesFloorImmediately: Bool           // the purchase alone exceeds today's cushion above the floor
        let monthsUntilFloorBreach: Int?              // WITH this purchase, within the horizon — nil means safe throughout
        let monthsUntilFloorBreachWithoutPurchase: Int? // for comparison — isolates what THIS purchase actually costs you
        let projectionHorizonMonths: Int
        let trajectory: [MonthlyLiquidityPoint]
        let maxAffordableWithinHorizon: Double
        let hasBrokerageAssets: Bool
    }

    static let horizonMonths = 24

    static func evaluate(
        profile: FinancialProfile,
        monthlyIncomeEstimate: Double,
        monthlyBudget: Double,
        purchaseAmount: Double,
        hasOngoingCost: Bool,
        ongoingMonthlyCost: Double
    ) -> Result {
        // Liquid assets and floor — savings + checking only, deliberately
        // excluding stocks/brokerage. Selling investments has real tax
        // consequences and is a separate decision, not something to
        // silently assume as "available."
        let savingsBalance = profile.assets.filter { $0.category == .savings }.reduce(0) { $0 + $1.balance }
        let checkingBalance = profile.assets.filter { $0.category == .checking }.reduce(0) { $0 + $1.balance }
        let liquidToday = savingsBalance + checkingBalance
        let combinedFloor = profile.liquiditySettings.savingsFloor + profile.liquiditySettings.checkingFloor
        let availableLiquidityToday = max(liquidToday - combinedFloor, 0)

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
        if profile.incomeTaxSettings.applyIncomeTax {
            let taxableSocialSecurity = rawSocialSecurityIncome * profile.incomeTaxSettings.socialSecurityTaxablePortion
            let taxableIncome = rawOrdinaryIncome + taxableSocialSecurity
            annualIncomeTax = TaxCalculator.taxOnRetirementWithdrawal(grossWithdrawal: taxableIncome, isMarried: isMarried, country: profile.country)
        }
        let monthlyTakeHomeIncome = (rawAnnualIncome - annualIncomeTax) / 12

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
        // point within the horizon, given current cash flow — accounts for
        // ongoing drawdown, not just today's snapshot.
        let maxAffordableWithinHorizon = max(liquidToday + cashFlowBefore * Double(horizonMonths) - combinedFloor, 0)

        let hasBrokerageAssets = profile.assets.contains { $0.category == .stocks }

        return Result(
            canAfford: canAfford,
            availableLiquidityToday: availableLiquidityToday,
            combinedFloor: combinedFloor,
            monthlyCashFlowBefore: cashFlowBefore,
            monthlyCashFlowAfter: cashFlowAfter,
            cashFlowAlreadyNegative: cashFlowAlreadyNegative,
            breachesFloorImmediately: breachesFloorImmediately,
            monthsUntilFloorBreach: monthsUntilFloorBreach,
            monthsUntilFloorBreachWithoutPurchase: monthsUntilFloorBreachWithoutPurchase,
            projectionHorizonMonths: horizonMonths,
            trajectory: trajectory,
            maxAffordableWithinHorizon: maxAffordableWithinHorizon,
            hasBrokerageAssets: hasBrokerageAssets
        )
    }
}
