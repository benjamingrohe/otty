import SwiftUI

struct ProjectionHistoryDebugView: View {
    @Bindable var viewModel: ProfileViewModel

    private var sortedHistory: [ProjectionSnapshot] {
        viewModel.projectionHistory.sorted { $0.monthKey > $1.monthKey }
    }

    var body: some View {
        List {
            if viewModel.projectionHistory.isEmpty {
                ContentUnavailableView(
                    "No history yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("A snapshot is recorded automatically each time you complete a monthly check-in.")
                )
            } else {
                Section {
                    Text("One snapshot per month, recorded automatically when a check-in completes. Re-completing a check-in for the same month replaces that month's snapshot rather than adding a duplicate.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(sortedHistory) { snapshot in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Circle()
                                    .fill(color(for: snapshot.status))
                                    .frame(width: 10, height: 10)
                                Text(snapshot.monthKey)
                                    .font(.headline)
                                Spacer()
                                Text(snapshot.date, format: .dateTime.month().day().year())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            HStack {
                                Text("Status")
                                Spacer()
                                Text(statusLabel(snapshot.status))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)

                            HStack {
                                Text("Projected ending balance")
                                Spacer()
                                Text(snapshot.projectedEndingBalance, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)

                            HStack {
                                Text("Total assets at check-in")
                                Spacer()
                                Text(snapshot.totalAssetValue, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)

                            if let runOut = snapshot.yearsUntilMoneyRunsOut {
                                Text("Permanent run-out projected \(runOut) years out")
                                    .font(.caption)
                                    .foregroundStyle(OttyTheme.warning)
                            }
                            if let shortfall = snapshot.firstShortfallYear, shortfall != snapshot.yearsUntilMoneyRunsOut {
                                Text("First shortfall projected \(shortfall) years out")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Projection History (Debug)")
        .tint(OttyTheme.primary)
    }

    private func color(for status: RunwayStatus) -> Color {
        switch status {
        case .green: return OttyTheme.primary
        case .yellow: return .yellow
        case .warning: return .orange
        case .red: return OttyTheme.warning
        }
    }

    private func statusLabel(_ status: RunwayStatus) -> String {
        switch status {
        case .green: return "On track"
        case .yellow: return "Close, some risk"
        case .warning: return "Temporary gap, recovers"
        case .red: return "Runs out"
        }
    }
}
