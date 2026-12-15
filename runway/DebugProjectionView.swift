import SwiftUI

struct DebugProjectionView: View {
    @Bindable var viewModel: ProfileViewModel
    /// When provided, shows this data instead of the base plan — e.g. a
    /// scenario's own stitched year-by-year result. nil (the default)
    /// preserves the original, base-plan-only behavior exactly.
    var overrideYearByYear: [YearProjection]? = nil
    var overrideTitle: String? = nil

    private var displayedYearByYear: [YearProjection] {
        overrideYearByYear ?? viewModel.result.yearByYear
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Tax figures are a planning approximation only — not tax advice. Uses simplified, flat (non-inflated) 2024-style federal brackets and a flat 15% capital gains rate, and ignores state taxes. Real estate sale proceeds are treated as tax-free. 401(k)/IRA assets are locked until age 60 (approximating the 59½ early-withdrawal penalty threshold). Totals below use real estate equity (value minus remaining mortgage), not raw market value.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .listRowBackground(OttyTheme.cardBackground)
                }

                ForEach(displayedYearByYear) { year in
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 10) {

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Income").font(.caption.bold()).foregroundStyle(.secondary)
                                    Text(currency(year.totalIncome)).font(.subheadline.bold())
                                }
                                Spacer()
                                VStack(alignment: .center, spacing: 2) {
                                    Text("Growth").font(.caption.bold()).foregroundStyle(.secondary)
                                    Text(currency(year.investmentGrowth)).font(.subheadline.bold())
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("Spending").font(.caption.bold()).foregroundStyle(.secondary)
                                    Text(currency(year.totalSpending)).font(.subheadline.bold())
                                    if viewModel.profile.spending.phases.useSpendingCurve {
                                        Text(phaseLabel(for: year.yearIndex))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.bottom, 4)

                            if year.unmetShortfall > 1 {
                                Text("⚠️ Unmet shortfall this year: \(currency(year.unmetShortfall))")
                                    .font(.caption.bold())
                                    .foregroundStyle(.red)
                                if year.couldCoverWithLockedRealEstate || year.couldCoverWithLockedEarly401k {
                                    Text("Locked resources could have covered this: " +
                                         [year.couldCoverWithLockedRealEstate ? "real estate" : nil,
                                          year.couldCoverWithLockedEarly401k ? "401(k) (pre-60)" : nil]
                                            .compactMap { $0 }.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundStyle(.blue)
                                }
                            }

                            Divider()

                            if !year.assetSnapshots.isEmpty {
                                Text("Assets")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)

                                ForEach(year.assetSnapshots) { snapshot in
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Circle()
                                                .fill(color(for: snapshot.category))
                                                .frame(width: 8, height: 8)
                                            Text(snapshot.assetName)
                                                .font(.subheadline.bold())
                                            if !snapshot.isAvailable {
                                                Text(snapshot.yearsLockedRemaining > 0 ? "LOCKED · \(snapshot.yearsLockedRemaining) yr" : "Locked")
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.gray.opacity(0.2))
                                                    .clipShape(Capsule())
                                                    .foregroundStyle(.secondary)
                                            }
                                        }

                                        HStack {
                                            Text("Start: \(currency(snapshot.startingBalance))")
                                            Spacer()
                                            Text("Growth: \(currency(snapshot.growth))")
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                        HStack {
                                            Text(snapshot.netContribution < 0 ? "Withdrawn: \(currency(-snapshot.netContribution))" : "Added: \(currency(snapshot.netContribution))")
                                                .foregroundStyle(snapshot.netContribution < 0 ? color(for: snapshot.category) : .secondary)
                                            Spacer()
                                            if snapshot.taxPaid > 0 {
                                                Text("Tax: \(currency(snapshot.taxPaid))")
                                                    .foregroundStyle(.orange)
                                            }
                                        }
                                        .font(.caption)

                                        if snapshot.mortgagePayoff > 0 {
                                            Text("Mortgage Payoff: \(currency(snapshot.mortgagePayoff))")
                                                .font(.caption)
                                                .foregroundStyle(.red)
                                        }

                                        HStack {
                                            Text("End (value): \(currency(snapshot.endingBalance))")
                                                .foregroundStyle(snapshot.endingBalance <= 0 ? .red : .secondary)
                                            Spacer()
                                            if snapshot.category == .realEstate && snapshot.equity != snapshot.endingBalance {
                                                Text("Equity: \(currency(snapshot.equity))")
                                                    .foregroundStyle(.teal)
                                            }
                                        }
                                        .font(.caption)
                                    }
                                    .padding(.bottom, 4)
                                }
                            }

                            if !year.incomeSnapshots.isEmpty {
                                Text("Income sources")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                    .padding(.top, year.assetSnapshots.isEmpty ? 0 : 4)

                                ForEach(year.incomeSnapshots) { snapshot in
                                    HStack {
                                        Text(snapshot.sourceName)
                                            .font(.caption)
                                        Spacer()
                                        Text(snapshot.isActive ? currency(snapshot.amount) : "not active")
                                            .font(.caption)
                                            .foregroundStyle(snapshot.isActive ? .primary : .secondary)
                                    }
                                }
                            }

                            if !year.fixedExpenseSnapshots.isEmpty || year.variableSpendingThisYear > 0 {
                                Text("Expenses")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 4)

                                ForEach(year.fixedExpenseSnapshots) { snapshot in
                                    HStack {
                                        Text(snapshot.name)
                                            .font(.caption)
                                        Spacer()
                                        Text(currency(snapshot.amount))
                                            .font(.caption)
                                    }
                                }

                                if year.variableSpendingThisYear > 0 {
                                    HStack {
                                        Text("Variable Spending")
                                            .font(.caption)
                                        Spacer()
                                        Text(currency(year.variableSpendingThisYear))
                                            .font(.caption)
                                    }
                                }
                            }

                            if year.totalTaxPaid > 0 {
                                Divider()
                                HStack {
                                    Text("Est. Tax Paid")
                                    Spacer()
                                    Text(currency(year.totalTaxPaid))
                                }
                                .font(.caption)
                                .foregroundStyle(.orange)
                            }
                        }
                        .padding(.vertical, 6)
                    } label: {
                        HStack {
                            Text(String(currentYear + year.yearIndex))
                                .font(.headline)
                            Spacer()
                            Text(currency(year.endingBalance))
                                .font(.subheadline.bold())
                                .foregroundStyle(year.endingBalance <= 0 ? .red : .primary)
                        }
                    }
                    .listRowBackground(OttyTheme.cardBackground)
                }
            }
            .navigationTitle(overrideTitle ?? "Year-by-Year Detail")
            .scrollContentBackground(.hidden)
            .background(OttyBackgroundView())
            .tint(OttyTheme.primary)
        }
    }

    private func color(for category: AssetCategory) -> Color {
        switch category {
        case .savings, .checking, .other: return .green
        case .retirement401k: return .orange
        case .stocks: return .purple
        case .realEstate: return .teal
        }
    }

    private func currency(_ value: Double) -> String {
        value.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
    }

    private func phaseLabel(for yearIndex: Int) -> String {
        let phases = viewModel.profile.spending.phases
        let referenceAge = (viewModel.profile.household.people.first?.currentAge ?? 0) + yearIndex
        if referenceAge < phases.slowGoStartAge {
            return "Go-Go"
        } else if referenceAge < phases.noGoStartAge {
            return "Slow-Go"
        } else {
            return "No-Go"
        }
    }
}
