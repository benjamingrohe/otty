import SwiftUI

/// A calendar-year retrospective: balance change, check-in consistency,
/// best/worst spending months, and how plan status moved across the year.
/// Reached from a completed year row in Monthly History.
struct YearInReviewView: View {
    let year: String
    let viewModel: ProfileViewModel

    private struct MonthSpend {
        let label: String
        let amount: Double
        let diff: Double // amount - current budget
    }

    private struct ReviewData {
        let startBalance: Double?
        let endBalance: Double?
        let monthsCompleted: Int
        let bestStreakInYear: Int
        let averageSpending: Double?
        let bestMonth: MonthSpend?
        let worstMonth: MonthSpend?
        let startStatus: RunwayStatus?
        let endStatus: RunwayStatus?
    }

    private func isConsecutiveMonth(_ earlier: String, _ later: String) -> Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        guard let earlierDate = formatter.date(from: earlier),
              let laterDate = formatter.date(from: later),
              let nextMonth = Calendar.current.date(byAdding: .month, value: 1, to: earlierDate) else { return false }
        return Calendar.current.isDate(nextMonth, equalTo: laterDate, toGranularity: .month)
    }

    private var data: ReviewData {
        let projectionForYear = viewModel.projectionHistory
            .filter { $0.monthKey.hasPrefix(year) }
            .sorted { $0.monthKey < $1.monthKey }

        let spendingForYear = viewModel.monthlySpendingHistory
            .filter { $0.monthKey.hasPrefix(year) }
            .sorted { $0.monthKey < $1.monthKey }

        let completedInYear = viewModel.completedCheckInMonths
            .filter { $0.hasPrefix(year) }
            .sorted()

        var bestStreak = completedInYear.isEmpty ? 0 : 1
        var current = 1
        for i in 1..<completedInYear.count {
            if isConsecutiveMonth(completedInYear[i - 1], completedInYear[i]) {
                current += 1
                bestStreak = max(bestStreak, current)
            } else {
                current = 1
            }
        }

        let budget = viewModel.monthlyBudget
        let bestRecord = spendingForYear.min { ($0.amount - budget) < ($1.amount - budget) }
        let worstRecord = spendingForYear.max { ($0.amount - budget) < ($1.amount - budget) }

        return ReviewData(
            startBalance: projectionForYear.first?.totalAssetValue,
            endBalance: projectionForYear.last?.totalAssetValue,
            monthsCompleted: completedInYear.count,
            bestStreakInYear: bestStreak,
            averageSpending: spendingForYear.isEmpty ? nil : spendingForYear.map(\.amount).reduce(0, +) / Double(spendingForYear.count),
            bestMonth: bestRecord.map { MonthSpend(label: $0.displayLabel, amount: $0.amount, diff: $0.amount - budget) },
            worstMonth: worstRecord.map { MonthSpend(label: $0.displayLabel, amount: $0.amount, diff: $0.amount - budget) },
            startStatus: projectionForYear.first?.status,
            endStatus: projectionForYear.last?.status
        )
    }

    private func statusLabel(_ status: RunwayStatus) -> String {
        switch status {
        case .green: return "On Track"
        case .yellow: return "At Risk"
        case .warning: return "Temporary Gap"
        case .red: return "Off Track"
        }
    }

    private func statusColor(_ status: RunwayStatus) -> Color {
        switch status {
        case .green: return OttyTheme.primary
        case .yellow: return .yellow
        case .warning: return .orange
        case .red: return OttyTheme.warning
        }
    }

    private func statusRank(_ status: RunwayStatus) -> Int {
        switch status {
        case .red: return 0
        case .warning: return 1
        case .yellow: return 2
        case .green: return 3
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 6) {
                    Text("🎉")
                        .font(.system(size: 44))
                    Text("\(year) in review")
                        .font(OttyTheme.headline(26))
                        .foregroundStyle(OttyTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                if let start = data.startBalance, let end = data.endBalance {
                    balanceCard(start: start, end: end)
                }

                consistencyCard

                if data.bestMonth != nil || data.worstMonth != nil {
                    spendingCard
                }

                if let startStatus = data.startStatus, let endStatus = data.endStatus {
                    statusJourneyCard(start: startStatus, end: endStatus)
                }
            }
            .padding()
        }
        .ottyBackground()
        .navigationTitle("\(year) in review")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func balanceCard(start: Double, end: Double) -> some View {
        let change = end - start
        let percentChange = start != 0 ? (change / start) * 100 : 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("Balance").ottyEyebrow()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start of \(year)").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                    Text(start, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(OttyTheme.textPrimary)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("End of \(year)").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                    Text(end, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(OttyTheme.numberAccent)
                }
            }
            HStack(spacing: 4) {
                Image(systemName: change >= 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                Text("\(change >= 0 ? "+" : "-")\(abs(change), format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) (\(change >= 0 ? "+" : "")\(percentChange, specifier: "%.1f")%)")
            }
            .font(.caption.bold())
            .foregroundStyle(change >= 0 ? OttyTheme.primary : OttyTheme.warning)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private var consistencyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Check-in consistency").ottyEyebrow()
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(data.monthsCompleted)/12")
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text("Months checked in").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").foregroundStyle(.orange).font(.caption)
                        Text("\(data.bestStreakInYear)")
                            .font(.system(size: 22, weight: .bold, design: .serif))
                            .foregroundStyle(OttyTheme.textPrimary)
                    }
                    Text("Best streak this year").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private var spendingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Spending").ottyEyebrow()
            if let average = data.averageSpending {
                Text("Averaged \(average, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))/mo")
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
            }
            if let best = data.bestMonth, best.diff < 0 {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill").foregroundStyle(OttyTheme.primary).font(.caption)
                    Text("Best month: \(best.label), \(abs(best.diff), format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) under budget")
                }
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
            }
            if let worst = data.worstMonth, worst.diff > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(OttyTheme.warning).font(.caption)
                    Text("Toughest month: \(worst.label), \(worst.diff, format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) over budget")
                }
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private func statusJourneyCard(start: RunwayStatus, end: RunwayStatus) -> some View {
        let improved = statusRank(end) > statusRank(start)
        let declined = statusRank(end) < statusRank(start)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Plan status").ottyEyebrow()
            HStack(spacing: 10) {
                statusPill(start)
                Image(systemName: "arrow.right").foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                statusPill(end)
            }
            if improved {
                Text("Your plan improved over the course of \(year).")
                    .font(.caption).foregroundStyle(OttyTheme.primary)
            } else if declined {
                Text("Your plan's status slipped over the course of \(year).")
                    .font(.caption).foregroundStyle(OttyTheme.textSecondary)
            } else {
                Text("Your plan held steady throughout \(year).")
                    .font(.caption).foregroundStyle(OttyTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private func statusPill(_ status: RunwayStatus) -> some View {
        Text(statusLabel(status))
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(statusColor(status))
            .clipShape(Capsule())
    }
}
