import SwiftUI

struct ProfileView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var showingWizard = false
    @State private var assetSheetContext: AssetSheetContext? = nil
    @State private var incomeSheetContext: IncomeSheetContext? = nil
    @State private var showingSpendingEditor = false
    @State private var showingGoalEditor = false

    /// What the Goal row shows: the retirement age if they named one, plus what the money is for.
    private var goalSummary: String {
        let purpose = viewModel.profile.goal.goalType.rawValue
        if let age = viewModel.profile.goal.statedTargetAge {
            return "Stop at \(age) · \(purpose)"
        }
        return purpose
    }
    @State private var showingResetConfirmation = false
    @State private var showingSaveScenario = false
    @State private var newScenarioName = ""
    @State private var scenarioPendingLoad: SavedScenario? = nil
    @State private var showingInjectMonthSheet = false
    @State private var injectMonthsAgo = 1
    @State private var injectSpendAmount: Double = 0

    var body: some View {
        NavigationStack {
            List {
                Text("Me")
                    .font(OttyTheme.headline(28))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 4, trailing: 20))

                // Household
                VStack(alignment: .leading, spacing: 10) {
                    Text("Household").ottyEyebrow()
                    ForEach(viewModel.profile.household.people) { person in
                        HStack {
                            Text(person.name)
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text("Age \(person.currentAge) · Life Exp. \(person.lifeExpectancy)")
                                .font(.subheadline)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        if person.id != viewModel.profile.household.people.last?.id {
                            Divider()
                        }
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                // Assets
                Text("Assets").ottyEyebrow()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 10, leading: 26, bottom: 2, trailing: 20))

                if viewModel.profile.assets.isEmpty {
                    Text("No assets added yet.")
                        .font(.subheadline)
                        .foregroundStyle(OttyTheme.textSecondary)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 2, leading: 26, bottom: 6, trailing: 20))
                } else {
                    ForEach(viewModel.profile.assets) { asset in
                        HStack {
                            Text(asset.name)
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text(displayValue(for: asset), format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        .ottyCard()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            assetSheetContext = .edit(asset)
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                viewModel.profile.assets.removeAll { $0.id == asset.id }
                                viewModel.notifyDataChanged()
                                viewModel.save()
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(OttyTheme.warning)
                        }
                    }
                }

                Button {
                    assetSheetContext = .add
                } label: {
                    Label("Add asset", systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(OttyTheme.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 8, trailing: 20))

                // Income Sources
                Text("Income sources").ottyEyebrow()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 10, leading: 26, bottom: 2, trailing: 20))

                if viewModel.profile.incomeSources.isEmpty {
                    Text("No income sources added yet.")
                        .font(.subheadline)
                        .foregroundStyle(OttyTheme.textSecondary)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 2, leading: 26, bottom: 6, trailing: 20))
                } else {
                    ForEach(viewModel.profile.incomeSources) { source in
                        HStack {
                            Text(source.name)
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text(source.annualAmount, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        .ottyCard()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            incomeSheetContext = .edit(source)
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                viewModel.profile.incomeSources.removeAll { $0.id == source.id }
                                viewModel.notifyDataChanged()
                                viewModel.save()
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(OttyTheme.warning)
                        }
                    }
                }

                Button {
                    incomeSheetContext = .add
                } label: {
                    Label("Add income source", systemImage: "plus")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(OttyTheme.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 8, trailing: 20))

                // Spending & Goal
                VStack(alignment: .leading, spacing: 10) {
                    Text("Spending & goal").ottyEyebrow()
                    Button {
                        showingSpendingEditor = true
                    } label: {
                        HStack {
                            Text("Annual spending")
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text(viewModel.profile.spending.currentAnnualSpending, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                .foregroundStyle(OttyTheme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                        }
                    }
                    .buttonStyle(.plain)
                    Divider()
                    Button {
                        showingGoalEditor = true
                    } label: {
                        HStack {
                            Text("Goal")
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text(goalSummary)
                                .foregroundStyle(OttyTheme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                        }
                    }
                    .buttonStyle(.plain)
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                // Monthly Check-In
                VStack(alignment: .leading, spacing: 8) {
                    NavigationLink {
                        CheckInHistoryView(viewModel: viewModel)
                    } label: {
                        HStack {
                            Label("Monthly check-in", systemImage: "calendar.badge.clock")
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            if viewModel.checkInStreak > 0 {
                                HStack(spacing: 4) {
                                    Image(systemName: "flame.fill")
                                        .foregroundStyle(.orange)
                                    Text("\(viewModel.checkInStreak)")
                                }
                                .font(.subheadline)
                                .foregroundStyle(OttyTheme.textSecondary)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                        }
                    }
                    .buttonStyle(.plain)
                    Text("Review past check-ins, update an older month's numbers, or check in for last month if you haven't yet.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                // Edit all details
                Button {
                    showingWizard = true
                } label: {
                    Text("Edit all details")
                }
                .buttonStyle(.ottyPrimary)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                // Settings / Debug — each destination is its own List row. Having
                // multiple NavigationLinks stacked inside ONE row confuses List's
                // navigation handling: it can push the wrong destination regardless
                // of which link was tapped, with the "missing" one appearing when
                // you go back. One NavigationLink per row avoids this entirely.
                NavigationLink {
                    CountrySettingsView(viewModel: viewModel)
                } label: {
                    HStack {
                        Label("Country & currency", systemImage: "globe.europe.africa")
                            .foregroundStyle(OttyTheme.textPrimary)
                        Spacer()
                        Text("\(viewModel.profile.country.flag) \(viewModel.profile.country.currencyCode)")
                            .font(.system(size: 14))
                            .foregroundStyle(OttyTheme.textSecondary)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 2, trailing: 20))

                NavigationLink {
                    SettingsView(viewModel: viewModel)
                } label: {
                    HStack {
                        Label("Settings", systemImage: "gearshape")
                            .foregroundStyle(OttyTheme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 2, trailing: 20))

                FeedbackRow()
                    .ottyCard()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                #if DEBUG
                NavigationLink {
                    SamplePersonasView(viewModel: viewModel)
                } label: {
                    HStack {
                        Label("Sample personas (Debug)", systemImage: "person.2")
                            .foregroundStyle(OttyTheme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                NavigationLink {
                    DebugProjectionView(viewModel: viewModel)
                } label: {
                    HStack {
                        Label("Year-by-Year Detail (Debug)", systemImage: "chart.xyaxis.line")
                            .foregroundStyle(OttyTheme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                NavigationLink {
                    ProjectionHistoryDebugView(viewModel: viewModel)
                } label: {
                    HStack {
                        Label("Projection History (Debug)", systemImage: "clock.arrow.circlepath")
                            .foregroundStyle(OttyTheme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                Text("Settings includes liquidity safety floors. The debug view is a detailed breakdown of the model's assumptions, year by year.")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .padding(.horizontal, 26)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
                #endif

                // Debug: test history injection — no system clock changes,
                // doesn't touch actual profile data.
                #if DEBUG
                Text("TEST HISTORY (Debug)").ottyEyebrow()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 10, leading: 26, bottom: 2, trailing: 20))

                Button {
                    injectMonthsAgo = 1
                    injectSpendAmount = viewModel.monthlyBudget
                    showingInjectMonthSheet = true
                } label: {
                    HStack {
                        Label("Inject Single Test Month", systemImage: "calendar.badge.plus")
                            .foregroundStyle(OttyTheme.primary)
                        Spacer()
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                Button {
                    viewModel.generateTestHistory()
                } label: {
                    HStack {
                        Label("Generate 14 Months of Test History", systemImage: "wand.and.stars")
                            .foregroundStyle(OttyTheme.primary)
                        Spacer()
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                Button(role: .destructive) {
                    viewModel.clearAllTestHistory()
                } label: {
                    HStack {
                        Label("Clear All Test History", systemImage: "trash")
                            .foregroundStyle(OttyTheme.warning)
                        Spacer()
                    }
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))

                Text("Writes fake spending, balance, and asset history without changing the system clock or going through real check-ins. Doesn't touch your actual assets, income, or spending setup.")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .padding(.horizontal, 26)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
                #endif

                // Saved scenarios — a real, user-facing feature (not gated):
                // save named snapshots of the whole profile to compare setups
                // and switch back later.
                Text("Saved setups").ottyEyebrow()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 10, leading: 26, bottom: 2, trailing: 20))

                ForEach(viewModel.savedScenarios) { scenario in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scenario.name)
                                .foregroundStyle(OttyTheme.textPrimary)
                            Text(scenario.savedDate, format: .dateTime.month().day().year().hour().minute())
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.uturn.backward.circle")
                            .foregroundStyle(OttyTheme.primary)
                    }
                    .ottyCard()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        scenarioPendingLoad = scenario
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            viewModel.deleteScenario(scenario)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(OttyTheme.warning)
                    }
                }

                if viewModel.savedScenarios.isEmpty {
                    Text("No saved setups yet.")
                        .font(.subheadline)
                        .foregroundStyle(OttyTheme.textSecondary)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 2, leading: 26, bottom: 6, trailing: 20))
                }

                Group {
                    Button {
                        newScenarioName = ""
                        showingSaveScenario = true
                    } label: {
                        Label("Save current setup", systemImage: "plus")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(OttyTheme.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    )

                    Text("Snapshots everything (household, assets, income, spending, goal) under a name, so you can switch back anytime. What-ifs live in Explore.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                // Restart Onboarding — a real, user-facing reset option (not
                // gated): wipes data and redoes setup from scratch.
                VStack(alignment: .leading, spacing: 8) {
                    Button(role: .destructive) {
                        showingResetConfirmation = true
                    } label: {
                        Label("Restart onboarding", systemImage: "arrow.counterclockwise")
                    }
                    .foregroundStyle(OttyTheme.warning)
                    Text("Wipes all data and takes you back through the setup wizard from scratch.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 24, trailing: 20))
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(OttyBackgroundView())
            .tint(OttyTheme.primary)
            .toolbar(.hidden, for: .navigationBar)
            .fullScreenCover(isPresented: $showingWizard) {
                OnboardingWizardView(viewModel: viewModel)
            }
            .alert(
                "Restart Onboarding?",
                isPresented: $showingResetConfirmation
            ) {
                Button("Restart", role: .destructive) {
                    viewModel.resetForDebugging()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes all your data — household, assets, income, spending, goal, and check-in history — and takes you back to the very first setup screen.")
            }
            .alert("Save Scenario", isPresented: $showingSaveScenario) {
                TextField("Scenario name", text: $newScenarioName)
                Button("Save") {
                    viewModel.saveCurrentScenario(name: newScenarioName)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Snapshots your current household, assets, income, spending, and goal under this name.")
            }
            .alert(
                "Load Scenario?",
                isPresented: Binding(
                    get: { scenarioPendingLoad != nil },
                    set: { if !$0 { scenarioPendingLoad = nil } }
                )
            ) {
                Button("Load", role: .destructive) {
                    if let scenario = scenarioPendingLoad {
                        viewModel.loadScenario(scenario)
                    }
                    scenarioPendingLoad = nil
                }
                Button("Cancel", role: .cancel) {
                    scenarioPendingLoad = nil
                }
            } message: {
                if let scenario = scenarioPendingLoad {
                    Text("This replaces your current household, assets, income, spending, and goal with the \"\(scenario.name)\" snapshot. Your current data will be lost unless you've saved it as a scenario too.")
                }
            }
            .sheet(isPresented: $showingInjectMonthSheet) {
                NavigationStack {
                    Form {
                        Section("Which month") {
                            Stepper("\(injectMonthsAgo) month\(injectMonthsAgo == 1 ? "" : "s") ago", value: $injectMonthsAgo, in: 1...36)
                        }
                        Section("Spend amount") {
                            LiveCurrencyField(placeholder: "Amount", value: $injectSpendAmount)
                            Text("Your current budget is \(viewModel.monthlyBudget, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))/mo — enter above or below it to test over- or under-spending.")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(OttyBackgroundView())
                    .tint(OttyTheme.primary)
                    .navigationTitle("Inject Test Month")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showingInjectMonthSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Inject") {
                                viewModel.injectTestMonth(monthsAgo: injectMonthsAgo, spendAmount: injectSpendAmount)
                                showingInjectMonthSheet = false
                            }
                        }
                    }
                }
            }
            .sheet(item: $assetSheetContext) { context in
                AddAssetSheet(viewModel: viewModel, context: context)
            }
            .sheet(item: $incomeSheetContext) { context in
                AddIncomeSheet(viewModel: viewModel, context: context)
            }
            .sheet(isPresented: $showingSpendingEditor) {
                NavigationStack {
                    SpendingStepView(viewModel: viewModel)
                        .ottyBackground()
                        .navigationTitle("Spending")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { viewModel.save(); showingSpendingEditor = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingGoalEditor) {
                NavigationStack {
                    GoalStepView(viewModel: viewModel)
                        .ottyBackground()
                        .navigationTitle("Goal")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { viewModel.save(); showingGoalEditor = false }
                            }
                        }
                }
            }
        }
    }

    /// For real estate, show equity (value minus mortgage) rather than raw market value,
    /// so the totals reflect actual net worth rather than overstating it.
    private func displayValue(for asset: Asset) -> Double {
        guard asset.category == .realEstate else { return asset.balance }
        return max(asset.balance - asset.mortgageBalance, 0)
    }
}
