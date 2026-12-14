import SwiftUI

/// Compares each eligible asset's OBSERVED growth (from actual check-in history)
/// against the growth rate the plan ASSUMES for it — a genuine signal, not a
/// guess, once enough history has accumulated.
///
/// Deliberately scoped to only 401(k)/IRA, Stocks/Brokerage, and Real Estate.
/// Savings/Checking are excluded: their balance changes reflect spending and
/// income, not investment growth, so comparing them against a "growth rate"
/// would be actively misleading.
///
/// Requires at least 6 months of history per asset before making any claim —
/// a shorter window is too noisy (market volatility, timing effects) to
/// annualize into a meaningful signal.
struct AssetGrowthCheckCard: View {
    let profile: FinancialProfile
    let assetHistory: [AssetHistoryEntry]

    private static let eligibleCategories: Set<AssetCategory> = [.retirement401k, .stocks, .realEstate]
    private static let minimumMonthsRequired = 6
    private static let notableGapPercent = 3.0 // percentage points before we say anything

    private struct GrowthCheck: Identifiable {
        var id: UUID { assetID }
        let assetID: UUID
        let name: String
        let category: AssetCategory
        let assumedAnnualRatePercent: Double
        let observedAnnualRatePercent: Double
        let monthsTracked: Int
    }

    private func monthsBetween(_ start: String, _ end: String) -> Int? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        guard let startDate = formatter.date(from: start), let endDate = formatter.date(from: end) else { return nil }
        let components = Calendar.current.dateComponents([.month], from: startDate, to: endDate)
        return components.month
    }

    private var checks: [GrowthCheck] {
        profile.assets.compactMap { asset -> GrowthCheck? in
            guard Self.eligibleCategories.contains(asset.category) else { return nil }
            let entries = assetHistory
                .filter { $0.assetID == asset.id }
                .sorted { $0.monthKey < $1.monthKey }
            guard let first = entries.first, let last = entries.last, entries.count >= 2, first.balance > 0 else { return nil }
            guard let months = monthsBetween(first.monthKey, last.monthKey), months >= Self.minimumMonthsRequired else { return nil }

            let growthFactor = last.balance / first.balance
            let observedAnnualRate = (pow(growthFactor, 12.0 / Double(months)) - 1) * 100

            return GrowthCheck(
                assetID: asset.id,
                name: asset.name,
                category: asset.category,
                assumedAnnualRatePercent: asset.annualGrowthRate * 100,
                observedAnnualRatePercent: observedAnnualRate,
                monthsTracked: months
            )
        }
    }

    var body: some View {
        if !checks.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("ASSET GROWTH CHECK").ottyEyebrow()

                ForEach(checks) { check in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle()
                                .fill(check.category.trajectoryColor)
                                .frame(width: 8, height: 8)
                            Text(check.name)
                                .font(.subheadline.bold())
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text("\(check.monthsTracked) mo tracked")
                                .font(.caption2)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }

                        let gap = check.observedAnnualRatePercent - check.assumedAnnualRatePercent
                        HStack(spacing: 4) {
                            Text("Observed: \(check.observedAnnualRatePercent, specifier: "%.1f")%/yr")
                            Text("·")
                            Text("Plan assumes: \(check.assumedAnnualRatePercent, specifier: "%.1f")%/yr")
                        }
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)

                        if abs(gap) >= Self.notableGapPercent {
                            Text(gap > 0
                                 ? "Running ahead of what your plan assumes for this asset."
                                 : "Running behind what your plan assumes for this asset — worth keeping an eye on.")
                                .font(.caption)
                                .foregroundStyle(gap > 0 ? OttyTheme.primary : OttyTheme.warning)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if check.id != checks.last?.id {
                        Divider()
                    }
                }

                Divider()
                Text("Based on your check-in history for each asset (needs at least 6 months to compute). A short window can be noisy — treat this as a rough directional signal, not a precise measurement.")
                    .font(.caption2)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ottyCard()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("ASSET GROWTH CHECK").ottyEyebrow()
                Text("Once your 401(k)/IRA, Stocks, or Real Estate have at least 6 months of check-in history, this card will compare their actual growth against what your plan assumes.")
                    .font(.system(size: 14))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ottyCard()
        }
    }
}
