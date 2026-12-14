import Foundation

/// Reference statistics sourced from published third-party data — NOT collected
/// from other users of this app (there's no backend or user accounts to gather
/// that from). Baked into the app at build time rather than fetched live, so
/// the app remains fully offline with no network dependency. To refresh:
/// re-search for current figures and update the tables below; there's no
/// in-app update mechanism.
///
/// Sources:
/// - Net worth by age: Federal Reserve Survey of Consumer Finances, 2022 data
///   (the most recent available — the Fed's 2025 survey was underway as of
///   this writing, with results expected late 2026). Figures are MEDIAN, the
///   more representative benchmark since averages are skewed sharply upward by
///   a small number of very high net worth households.
/// - 401(k)/IRA balance by age: Fidelity Investments, Q2 2026 data (26,800
///   corporate plans, 25.6 million participants, as of March 31, 2026).
///   Figures are AVERAGE, as that's what Fidelity publishes in this table —
///   medians for the same brackets run considerably lower for the same
///   skew reason noted above.
///
/// Data last refreshed: August 2026.
enum PeerBenchmarkData {
    struct AgeBracket {
        let minAge: Int
        let maxAge: Int  // inclusive; use Int.max for an open-ended top bracket
        let medianNetWorth: Double
        let averageRetirementBalance: Double
    }

    /// Ordered by age; each bracket's retirement-balance figure is interpolated
    /// from Fidelity's 5-year bands to align with the Fed's net-worth bands.
    static let brackets: [AgeBracket] = [
        AgeBracket(minAge: 0, maxAge: 34, medianNetWorth: 39_000, averageRetirementBalance: 33_500),   // ~avg of Fidelity's 20-24/25-29/30-34
        AgeBracket(minAge: 35, maxAge: 44, medianNetWorth: 135_600, averageRetirementBalance: 100_800), // ~avg of 35-39/40-44
        AgeBracket(minAge: 45, maxAge: 54, medianNetWorth: 247_200, averageRetirementBalance: 189_500), // ~avg of 45-49/50-54
        AgeBracket(minAge: 55, maxAge: 64, medianNetWorth: 364_500, averageRetirementBalance: 259_100), // ~avg of 55-59/60-64
        AgeBracket(minAge: 65, maxAge: 74, medianNetWorth: 409_900, averageRetirementBalance: 261_600), // ~avg of 65-69/70+
        AgeBracket(minAge: 75, maxAge: Int.max, medianNetWorth: 335_600, averageRetirementBalance: 264_500)
    ]

    static func bracket(for age: Int) -> AgeBracket {
        brackets.first { age >= $0.minAge && age <= $0.maxAge } ?? brackets[brackets.count / 2]
    }

    static func bracketLabel(_ bracket: AgeBracket) -> String {
        bracket.maxAge == Int.max ? "\(bracket.minAge)+" : "\(bracket.minAge)–\(bracket.maxAge)"
    }
}
