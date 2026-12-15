import SwiftUI

/// Reached from Profile's "Monthly Check-In" entry — shows any outstanding
/// check-in for last month prominently at the top, then a list of every past
/// check-in with the date it was actually recorded and which month it's
/// for (these can differ, since checking in early in a new month still
/// targets the prior month by default). Each entry has an "Update Info" CTA
/// to redo it, which overwrites rather than duplicates that month's data.
struct CheckInHistoryView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var checkInTargetMonth: String? = nil

    private var sortedSnapshots: [ProjectionSnapshot] {
        viewModel.projectionHistory.sorted { $0.monthKey > $1.monthKey }
    }

    private func recordedDateLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM d"
        return formatter.string(from: date)
    }

    var body: some View {
        List {
            if viewModel.hasOutstandingPreviousMonthCheckIn {
                Button {
                    checkInTargetMonth = viewModel.previousMonthKey()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Check in now for last month")
                                .font(.subheadline.bold())
                                .foregroundStyle(OttyTheme.primary)
                            Text(viewModel.monthDisplayName(viewModel.previousMonthKey(), includeYear: true))
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                }
                .buttonStyle(.plain)
                .padding(.vertical, 4)
                .padding(.horizontal, 16)
                .background(OttyTheme.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
            }

            if !sortedSnapshots.isEmpty {
                Text("Past check-ins").ottyEyebrow()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 10, leading: 26, bottom: 2, trailing: 20))

                ForEach(sortedSnapshots) { snapshot in
                    let spendingAmount = viewModel.actualSpending(forMonth: snapshot.monthKey)
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.monthDisplayName(snapshot.monthKey, includeYear: true))
                                .font(.subheadline.bold())
                                .foregroundStyle(OttyTheme.textPrimary)
                            Text("Checked in \(recordedDateLabel(snapshot.date)) for \(viewModel.monthDisplayName(snapshot.monthKey))")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }

                        Divider()

                        // Both figures shown here are manually entered during
                        // the check-in — spending on the Spending step,
                        // balance via the asset deltas on the Assets step —
                        // so both belong on this summary equally.
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Spending").ottyEyebrow()
                                Text(spendingAmount, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(OttyTheme.numberAccent)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Balance").ottyEyebrow()
                                Text(snapshot.totalAssetValue, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(OttyTheme.textPrimary)
                            }
                        }

                        Button {
                            checkInTargetMonth = snapshot.monthKey
                        } label: {
                            Text("Update info")
                                .font(.caption.bold())
                                .foregroundStyle(OttyTheme.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    .ottyCard()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            viewModel.deleteCheckIn(forMonth: snapshot.monthKey)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }

            if sortedSnapshots.isEmpty && !viewModel.hasOutstandingPreviousMonthCheckIn {
                Text("No check-ins yet.")
                    .font(.subheadline)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Check-Ins")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: Binding(
            get: { checkInTargetMonth != nil },
            set: { if !$0 { checkInTargetMonth = nil } }
        )) {
            if let checkInTargetMonth {
                MonthlyCheckInView(
                    viewModel: viewModel,
                    isPresented: Binding(
                        get: { self.checkInTargetMonth != nil },
                        set: { if !$0 { self.checkInTargetMonth = nil } }
                    ),
                    targetMonth: checkInTargetMonth
                )
            }
        }
    }
}
