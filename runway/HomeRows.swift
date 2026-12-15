import SwiftUI

// MARK: - Check-in row (Home)

/// The monthly check-in as one row under the answer: start it when it's due, otherwise open the history.
struct CheckInRow: View {
    let monthName: String
    let isDue: Bool
    let wasSkipped: Bool
    let streak: Int
    let onStart: () -> Void
    let onOpenHistory: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: isDue ? onStart : onOpenHistory) {
                HStack(spacing: 12) {
                    Image(systemName: isDue ? "calendar.badge.clock" : "checkmark.seal.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(isDue ? OttyTheme.warning : OttyTheme.primary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(OttyTheme.textPrimary)
                        Text(detail)
                            .font(.system(size: 13))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isDue {
                Button("Start", action: onStart)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(OttyTheme.primary, in: Capsule())
                    .buttonStyle(.plain)
            } else {
                Button(action: onOpenHistory) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
        .ottyCard()
    }

    private var title: String {
        if isDue { return "\(monthName) check-in" }
        if wasSkipped { return "\(monthName) skipped" }
        return "\(monthName) checked in"
    }

    private var detail: String {
        let run = streak > 1 ? "\(streak) months in a row" : nil
        if isDue { return ["About a minute", run].compactMap { $0 }.joined(separator: " · ") }
        return [run, "See your check-ins"].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - What-if row (Home)

/// A pinned what-if: dashed, so it reads as "not your plan", with the difference from the plan.
struct ExploringRow: View {
    let item: ExploringItem

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("\(item.when) · \(item.difference)")
                    .font(.system(size: 13))
                    .foregroundStyle(item.isWorse ? OttyTheme.warning : OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OttyTheme.textSecondary.opacity(0.6))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OttyTheme.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(OttyTheme.primary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Check-ins screen

/// Everything about past months that used to sit on Home: the journey, last month and the history.
struct CheckInsView: View {
    @Bindable var viewModel: ProfileViewModel

    var body: some View {
        ZStack {
            OttyBackgroundView()
            ScrollView {
                VStack(spacing: 16) {
                    CheckInTimelineCard(
                        entries: viewModel.checkInTimeline,
                        streak: viewModel.checkInStreak,
                        longestStreak: viewModel.longestCheckInStreak,
                        totalMonthsCheckedIn: viewModel.totalMonthsCheckedIn,
                        viewModel: viewModel
                    )

                    if let lastMonth = viewModel.pastMonthlySpending.first {
                        LastMonthSpendingRecapCard(
                            lastMonth: lastMonth,
                            monthlyBudget: viewModel.monthlyBudget,
                            fixedCostsLastMonth: viewModel.currentMonthlyFixedTotal
                        )
                    }

                    // "Extra spending room" only makes sense when the plan is fully on track.
                    if let analysis = viewModel.homeAnalysis, analysis.status == .green {
                        SpendingRoomCard(
                            monthlyAdjustment: analysis.monthlySpendingAdjustment,
                            currentFlexibleMonthlySpending: viewModel.profile.spending.variableMonthlySpending,
                            fixedCostsThisMonth: viewModel.currentMonthlyFixedTotal
                        )
                    }

                    MonthlyHistoryCard(
                        spendingRecords: viewModel.pastMonthlySpending,
                        projectionSnapshots: viewModel.pastProjectionHistory,
                        monthlyBudget: viewModel.monthlyBudget,
                        viewModel: viewModel
                    )
                }
                .padding()
            }
        }
        .navigationTitle("Your check-ins")
        .navigationBarTitleDisplayMode(.large)
    }
}
