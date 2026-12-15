import SwiftUI

/// Compares total assets and 401(k)/IRA balance against sourced, published
/// benchmarks for the person's age bracket (see PeerBenchmarkData.swift for
/// sources). Opt-in only — comparison features like this can genuinely
/// motivate some people and cause real distress for others, especially anyone
/// below the reference point during an already-hard financial moment, so this
/// is never shown unless explicitly turned on in Settings.
struct PeerComparisonCard: View {
    let profile: FinancialProfile

    private var age: Int { profile.household.simulationStartAge }
    private var bracket: PeerBenchmarkData.AgeBracket { PeerBenchmarkData.bracket(for: age) }
    private var totalAssets: Double {
        profile.totalEquity
    }
    private var retirementBalance: Double {
        profile.assets.filter { $0.category == .retirement401k }.reduce(0) { $0 + $1.balance }
    }

    private func comparison(actual: Double, benchmark: Double) -> (text: String, isAbove: Bool) {
        guard benchmark > 0 else { return ("no comparison available", true) }
        let ratio = actual / benchmark
        switch ratio {
        case 2.5...: return ("well above the typical range for your age", true)
        case 1.0..<2.5: return ("above the typical range for your age", true)
        case 0.5..<1.0: return ("below the typical range for your age", false)
        default: return ("notably below the typical range for your age", false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How you compare").ottyEyebrow()
            Text("Ages \(PeerBenchmarkData.bracketLabel(bracket))")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)

            comparisonRow(title: "Total assets", actual: totalAssets, benchmark: bracket.medianNetWorth, benchmarkLabel: "median")
            Divider()
            comparisonRow(title: "401(k)/IRA", actual: retirementBalance, benchmark: bracket.averageRetirementBalance, benchmarkLabel: "average")

            Divider()
            Text("Based on the Federal Reserve's Survey of Consumer Finances (2022, net worth) and Fidelity Investments (Q2 2026, 401(k)/IRA). Broad population figures that don't account for your specific circumstances, location, or goals — general context only, not a target to hit.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    @ViewBuilder
    private func comparisonRow(title: String, actual: Double, benchmark: Double, benchmarkLabel: String) -> some View {
        let result = comparison(actual: actual, benchmark: benchmark)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
                Spacer()
                Text(actual, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.numberAccent)
            }
            HStack(spacing: 4) {
                Image(systemName: result.isAbove ? "arrow.up" : "arrow.down")
                    .font(.caption.bold())
                Text("\(result.text) (\(benchmarkLabel): \(benchmark, format: .currency(code: AppCurrency.code).precision(.fractionLength(0))))")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption)
            .foregroundStyle(result.isAbove ? OttyTheme.primary : OttyTheme.textSecondary)
        }
    }
}
