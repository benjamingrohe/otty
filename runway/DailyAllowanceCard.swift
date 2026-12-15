import SwiftUI

/// Shows the person's CURRENT flexible (variable/discretionary) monthly spend
/// broken down to a daily figure, plus how much extra "stretch" room the plan
/// could support on top of that — the monthly headroom already computed by the
/// solver for SpendingHeadroomCard, expressed daily. The baseline figure is the
/// actual current variableMonthlySpending setting, NOT pre-adjusted by the
/// headroom — the two are shown separately (baseline vs. additional stretch) so
/// they don't double-count the same surplus. Fixed costs (rent, insurance,
/// etc.) are deliberately excluded — they're already committed and don't have a
/// meaningful "daily allowance" of their own.
///
/// Note: this is plan-level headroom split evenly across the days in the
/// current month, NOT a running "how much have I already spent today" figure —
/// we don't track actual spending at daily granularity (only monthly, via
/// check-ins), so a true day-by-day pacing feature would need that data first.
struct DailyAllowanceCard: View {
    let recommendedMonthlySpend: Double
    let monthlyHeadroom: Double // positive = surplus/stretch, negative = cut needed

    private var daysInCurrentMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: Date())?.count ?? 30
    }

    private var dailyAllowance: Double {
        recommendedMonthlySpend / Double(daysInCurrentMonth)
    }

    private var dailyStretch: Double {
        monthlyHeadroom / Double(daysInCurrentMonth)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Daily allowance").ottyEyebrow()

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(dailyAllowance, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text("/ day")
                    .font(.subheadline)
                    .foregroundStyle(OttyTheme.textSecondary)
            }

            if dailyStretch > 0.5 {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.right")
                    Text("+\(dailyStretch, format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) stretch available")
                }
                .font(.subheadline.bold())
                .foregroundStyle(OttyTheme.primary)
            } else if dailyStretch < -0.5 {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right")
                    Text("\(dailyStretch, format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) tighter than baseline")
                }
                .font(.subheadline.bold())
                .foregroundStyle(OttyTheme.warning)
            }

            Text("Your current flexible spending budget — groceries, dining, everything variable — split across \(daysInCurrentMonth) days this month. Fixed costs like rent aren't included, since they're already committed. Stretch is extra room your plan could support on top of this, not a live tracker of what you've spent today.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
        }
        .ottyCard()
    }
}
