import Foundation

/// A simplified tax engine for planning purposes only — NOT tax advice.
/// Uses the 2026 federal deduction and brackets (IRS, tax year 2026), which the
/// projection raises with inflation each year, and ignores state taxes. A retirement-account
/// withdrawal is taxed on top of the year's other ordinary income.
nonisolated struct TaxBracket {
    let rate: Double
    let upTo: Double? // nil = no upper bound (top bracket)
}

nonisolated struct TaxCalculator {

    /// Simplified flat long-term capital gains rate.
    static let capitalGainsRate: Double = 0.15

    static func standardDeduction(isMarried: Bool) -> Double {
        isMarried ? 32_200 : 16_100
    }

    static func brackets(isMarried: Bool) -> [TaxBracket] {
        if isMarried {
            return [
                TaxBracket(rate: 0.10, upTo: 24_800),
                TaxBracket(rate: 0.12, upTo: 100_800),
                TaxBracket(rate: 0.22, upTo: 211_400),
                TaxBracket(rate: 0.24, upTo: 403_550),
                TaxBracket(rate: 0.32, upTo: 512_450),
                TaxBracket(rate: 0.35, upTo: 768_700),
                TaxBracket(rate: 0.37, upTo: nil)
            ]
        } else {
            return [
                TaxBracket(rate: 0.10, upTo: 12_400),
                TaxBracket(rate: 0.12, upTo: 50_400),
                TaxBracket(rate: 0.22, upTo: 105_700),
                TaxBracket(rate: 0.24, upTo: 201_775),
                TaxBracket(rate: 0.32, upTo: 256_225),
                TaxBracket(rate: 0.35, upTo: 640_600),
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

    /// Spain's IRPF general scale (state + standard regional), per taxpayer.
    static let spainBrackets: [TaxBracket] = [
        TaxBracket(rate: 0.19, upTo: 12_450),
        TaxBracket(rate: 0.24, upTo: 20_200),
        TaxBracket(rate: 0.30, upTo: 35_200),
        TaxBracket(rate: 0.37, upTo: 60_000),
        TaxBracket(rate: 0.45, upTo: 300_000),
        TaxBracket(rate: 0.47, upTo: nil)
    ]
    static let spainPersonalAllowance: Double = 5_550

    static func progressive(_ income: Double, _ brackets: [TaxBracket]) -> Double {
        guard income > 0 else { return 0 }
        var remaining = income, lower: Double = 0, tax: Double = 0
        for bracket in brackets {
            let upper = bracket.upTo ?? .infinity
            let amount = min(remaining, upper - lower)
            if amount > 0 { tax += amount * bracket.rate; remaining -= amount }
            lower = upper
            if remaining <= 0 { break }
        }
        return tax
    }

    /// Income tax on a year's gross ordinary income for the household.
    static func incomeTax(_ income: Double, isMarried: Bool, country: Country) -> Double {
        switch country {
        case .unitedStates:
            return ordinaryIncomeTax(onTaxableIncome: max(income - standardDeduction(isMarried: isMarried), 0), isMarried: isMarried)
        case .spain:
            // Each partner files on their own: approximated as half the household income each.
            // The personal allowance works as a credit at the bottom rates.
            let perPerson = isMarried ? income / 2 : income
            let tax = progressive(perPerson, spainBrackets) - progressive(min(perPerson, spainPersonalAllowance), spainBrackets)
            return (isMarried ? 2 : 1) * max(tax, 0)
        }
    }

    /// Tax owed on a gross 401(k)/IRA withdrawal, after the standard deduction.
    /// otherTaxableIncome: ordinary income already taxed this year (salary, pension,
    /// taxable Social Security). The withdrawal is taxed on top of it, so the
    /// deduction and lower brackets are only used once.
    static func taxOnRetirementWithdrawal(grossWithdrawal: Double, isMarried: Bool, otherTaxableIncome: Double = 0, country: Country = .unitedStates) -> Double {
        func total(_ income: Double) -> Double {
            incomeTax(income, isMarried: isMarried, country: country)
        }
        return total(otherTaxableIncome + grossWithdrawal) - total(otherTaxableIncome)
    }

    /// Solves (via binary search, since bracket tax is progressive/non-linear) for the
    /// gross 401(k)/IRA withdrawal needed so that, after tax, the household nets `netNeeded`.
    static func grossUpForOrdinaryIncomeTax(netNeeded: Double, isMarried: Bool, otherTaxableIncome: Double = 0, country: Country = .unitedStates) -> Double {
        guard netNeeded > 0 else { return 0 }
        var low = netNeeded
        var high = netNeeded * 2 + 100_000
        for _ in 0..<40 {
            let mid = (low + high) / 2
            let tax = taxOnRetirementWithdrawal(grossWithdrawal: mid, isMarried: isMarried, otherTaxableIncome: otherTaxableIncome, country: country)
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
    static func grossUpForCapitalGains(netNeeded: Double, gainFraction: Double, rate: Double = capitalGainsRate) -> Double {
        guard netNeeded > 0 else { return 0 }
        let effectiveRate = gainFraction * rate
        guard effectiveRate < 1 else { return netNeeded }
        return netNeeded / (1 - effectiveRate)
    }
}
