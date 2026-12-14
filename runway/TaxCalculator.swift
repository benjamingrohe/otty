import Foundation

/// A simplified tax engine for planning purposes only — NOT tax advice.
/// Uses approximate 2024-style federal bracket figures, held flat across the
/// simulation (not inflation-adjusted), ignores state taxes, and treats each
/// year's retirement-account withdrawal as the household's only ordinary income.
nonisolated struct TaxBracket {
    let rate: Double
    let upTo: Double? // nil = no upper bound (top bracket)
}

nonisolated struct TaxCalculator {

    /// Simplified flat long-term capital gains rate.
    static let capitalGainsRate: Double = 0.15

    static func standardDeduction(isMarried: Bool) -> Double {
        isMarried ? 29_200 : 14_600
    }

    static func brackets(isMarried: Bool) -> [TaxBracket] {
        if isMarried {
            return [
                TaxBracket(rate: 0.10, upTo: 23_200),
                TaxBracket(rate: 0.12, upTo: 94_300),
                TaxBracket(rate: 0.22, upTo: 201_050),
                TaxBracket(rate: 0.24, upTo: 383_900),
                TaxBracket(rate: 0.32, upTo: 487_450),
                TaxBracket(rate: 0.35, upTo: 731_200),
                TaxBracket(rate: 0.37, upTo: nil)
            ]
        } else {
            return [
                TaxBracket(rate: 0.10, upTo: 11_600),
                TaxBracket(rate: 0.12, upTo: 47_150),
                TaxBracket(rate: 0.22, upTo: 100_525),
                TaxBracket(rate: 0.24, upTo: 191_950),
                TaxBracket(rate: 0.32, upTo: 243_725),
                TaxBracket(rate: 0.35, upTo: 609_350),
                TaxBracket(rate: 0.37, upTo: nil)
            ]
        }
    }

    /// Progressive ordinary income tax on a given amount of taxable income
    /// (already net of the standard deduction).
    static func ordinaryIncomeTax(onTaxableIncome taxableIncome: Double, isMarried: Bool) -> Double {
        guard taxableIncome > 0 else { return 0 }
        var remaining = taxableIncome
        var lowerBound: Double = 0
        var tax: Double = 0
        for bracket in brackets(isMarried: isMarried) {
            let upper = bracket.upTo ?? .infinity
            let bracketSpan = upper - lowerBound
            let amountInBracket = min(remaining, bracketSpan)
            if amountInBracket > 0 {
                tax += amountInBracket * bracket.rate
                remaining -= amountInBracket
            }
            lowerBound = upper
            if remaining <= 0 { break }
        }
        return tax
    }

    /// Tax owed on a gross 401(k)/IRA withdrawal, after the standard deduction.
    static func taxOnRetirementWithdrawal(grossWithdrawal: Double, isMarried: Bool) -> Double {
        let taxableIncome = max(grossWithdrawal - standardDeduction(isMarried: isMarried), 0)
        return ordinaryIncomeTax(onTaxableIncome: taxableIncome, isMarried: isMarried)
    }

    /// Solves (via binary search, since bracket tax is progressive/non-linear) for the
    /// gross 401(k)/IRA withdrawal needed so that, after tax, the household nets `netNeeded`.
    static func grossUpForOrdinaryIncomeTax(netNeeded: Double, isMarried: Bool) -> Double {
        guard netNeeded > 0 else { return 0 }
        var low = netNeeded
        var high = netNeeded * 2 + 100_000
        for _ in 0..<40 {
            let mid = (low + high) / 2
            let tax = taxOnRetirementWithdrawal(grossWithdrawal: mid, isMarried: isMarried)
            let net = mid - tax
            if net < netNeeded {
                low = mid
            } else {
                high = mid
            }
        }
        return (low + high) / 2
    }

    /// Gross-up for a capital-gains withdrawal, where only `gainFraction` of the
    /// withdrawal amount is taxable gain (the rest is cost basis, tax-free).
    static func grossUpForCapitalGains(netNeeded: Double, gainFraction: Double) -> Double {
        guard netNeeded > 0 else { return 0 }
        let effectiveRate = gainFraction * capitalGainsRate
        guard effectiveRate < 1 else { return netNeeded }
        return netNeeded / (1 - effectiveRate)
    }
}
