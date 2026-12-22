import SwiftUI

enum AssetSheetContext: Identifiable {
    case add
    case edit(Asset)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let asset): return asset.id.uuidString
        }
    }
}

struct AssetsStepView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var sheetContext: AssetSheetContext? = nil

    var body: some View {
        List {
            Button {
                sheetContext = .add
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
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))

            if viewModel.profile.assets.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("No assets yet")
                    } icon: {
                        OttyMascotEmptyStateImage(size: 60)
                    }
                } description: {
                    Text("Add your savings, checking, retirement, and investment accounts.")
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(viewModel.profile.assets) { asset in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(asset.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(OttyTheme.textPrimary)

                        Text(detailText(for: asset))
                            .font(.subheadline)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ottyCard()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        sheetContext = .edit(asset)
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            deleteAsset(asset)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(OttyTheme.warning)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(OttyBackgroundView())
        .tint(OttyTheme.primary)
        .sheet(item: $sheetContext) { context in
            AddAssetSheet(viewModel: viewModel, context: context)
        }
    }

    private func deleteAsset(_ asset: Asset) {
        viewModel.profile.assets.removeAll { $0.id == asset.id }
        viewModel.notifyDataChanged()
        viewModel.save()
    }

    private func detailText(for asset: Asset) -> String {
        var text: String

        if asset.category == .realEstate {
            let equity = max(asset.balance - asset.mortgageBalance, 0)
            let equityText = equity.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            let valueText = asset.balance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            text = "Equity: \(equityText) (of \(valueText) value)"
            if let saleYear = asset.plannedSaleYear {
                text += " · sells in \(saleYear)"
            }
        } else {
            let balanceText = asset.balance.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
            text = "\(asset.category.rawValue) · \(balanceText) · \(PercentInput.format(asset.annualGrowthRate * 100, decimals: 1))%"
            if let earlyYear = asset.plannedEarlyAccessYear {
                text += " · drawn early from \(earlyYear)"
            }
        }

        if viewModel.profile.household.type == .couple {
            text += " · \(viewModel.profile.ownerName(for: asset.ownerID))"
        }
        return text
    }
}

enum GainScenario: String, CaseIterable, Identifiable {
    case conservative = "Conservative"
    case realistic = "Realistic"
    case aggressive = "Aggressive"
    case custom = "Custom"

    var id: String { rawValue }

    var percent: Double? {
        switch self {
        case .conservative: return 25
        case .realistic: return 50
        case .aggressive: return 75
        case .custom: return nil
        }
    }

    var label: String {
        guard let percent else { return rawValue }
        return "\(rawValue) (\(Int(percent))%)"
    }

    static func matching(percent: Double) -> GainScenario {
        for scenario in [conservative, realistic, aggressive] {
            if let p = scenario.percent, abs(p - percent) < 0.5 {
                return scenario
            }
        }
        return .custom
    }
}

/// Same pattern as GainScenario above, but the preset percent depends on the
/// asset category (e.g. Conservative means something different for a 401(k)
/// than for a checking account), so it reads from AssetCategory's own
/// preset properties rather than a single fixed value per case.
enum GrowthRateScenario: String, CaseIterable, Identifiable {
    case conservative = "Conservative"
    case realistic = "Realistic"
    case aggressive = "Aggressive"
    case custom = "Custom"

    var id: String { rawValue }

    /// Returns nil for .custom — there's no preset value to snap to.
    func percent(for category: AssetCategory) -> Double? {
        switch self {
        case .conservative: return category.conservativeGrowthRate * 100
        case .realistic: return category.defaultGrowthRate * 100
        case .aggressive: return category.aggressiveGrowthRate * 100
        case .custom: return nil
        }
    }

    func label(for category: AssetCategory) -> String {
        guard let percent = percent(for: category) else { return rawValue }
        let formatted = percent.formatted(.number.precision(.fractionLength(0...1)))
        return "\(rawValue) (\(formatted)%)"
    }

    /// Finds which preset (if any) matches a given percent for this
    /// category — falls back to .custom if it doesn't match any of them,
    /// so editing the number directly correctly deselects the presets.
    static func matching(percent: Double, for category: AssetCategory) -> GrowthRateScenario {
        for scenario in [conservative, realistic, aggressive] {
            if let p = scenario.percent(for: category), abs(p - percent) < 0.05 {
                return scenario
            }
        }
        return .custom
    }
}

struct AddAssetSheet: View {
    @Bindable var viewModel: ProfileViewModel
    var context: AssetSheetContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var category: AssetCategory = .savings
    @State private var balance: Double = 0
    @State private var growthRatePercent: Double = 2.0
    @State private var growthRateScenario: GrowthRateScenario = .realistic
    @State private var gainFractionPercent: Double = 50.0
    @State private var gainScenario: GainScenario = .realistic
    @State private var ownerID: UUID? = nil

    // Real estate specific state
    @State private var mortgageBalance: Double = 0
    @State private var mortgageYearsRemaining: Int = 15
    @State private var plannedSaleYear: Int = Calendar.current.component(.year, from: Date()) + 10
    @State private var saleChoice: SaleChoice = .notSure

    enum SaleChoice: String, CaseIterable, Identifiable {
        case no = "No", notSure = "Not sure", yes = "Yes, around…"
        var id: String { rawValue }
    }

    // 401(k) specific state
    @State private var drawEarly: Bool = false
    @State private var earlyAccessYear: Int = Calendar.current.component(.year, from: Date())

    private var isEditing: Bool {
        if case .edit = context { return true }
        return false
    }

    /// "Ben's 401(k)", "Joint savings", "Home": clear names when none is typed, so a couple
    /// never ends up with two rows both called "401(k)/IRA".
    private var defaultName: String {
        let short: String
        switch category {
        case .savings: short = "Savings"
        case .checking: short = "Checking"
        case .retirement401k: short = viewModel.profile.country == .spain ? "plan de pensiones" : "401(k)"
        case .stocks: short = "Brokerage"
        case .realEstate: return "Home"
        case .other: short = "Other savings"
        }
        guard viewModel.profile.household.type == .couple else { return short }
        if let person = viewModel.profile.household.people.first(where: { $0.id == ownerID }),
           !person.name.trimmingCharacters(in: .whitespaces).isEmpty {
            return "\(person.name)'s \(short)"
        }
        return ownerID == nil ? "Joint \(short.lowercased())" : short
    }

    private var saleYearRange: ClosedRange<Int> {
        let currentYear = Calendar.current.component(.year, from: Date())
        let upper = currentYear + viewModel.profile.household.totalPlanYears
        return currentYear...max(upper, currentYear)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField(defaultName, text: $name)
                        .foregroundStyle(OttyTheme.textPrimary)
                }

                Section("Category") {
                    Picker("Category", selection: $category) {
                        ForEach(AssetCategory.allCases) { cat in
                            Text(cat.displayName(in: viewModel.profile.country)).tag(cat)
                        }
                    }
                    .onChange(of: category) { _, newValue in
                        if !isEditing {
                            growthRatePercent = newValue.defaultGrowthRate * 100
                            growthRateScenario = .realistic
                        }
                    }
                }

                if viewModel.profile.household.type == .couple {
                    Section("Owner") {
                        Picker("Owner", selection: $ownerID) {
                            Text("Joint").tag(UUID?.none)
                            ForEach(viewModel.profile.household.people) { person in
                                Text(person.name).tag(UUID?.some(person.id))
                            }
                        }
                    }
                }

                Section(category == .realEstate ? "Current estimated market value" : "Current balance") {
                    LiveCurrencyField(placeholder: "Balance", value: $balance)
                }

                Section {
                    Picker("Assumption", selection: $growthRateScenario) {
                        ForEach(GrowthRateScenario.allCases) { scenario in
                            Text(scenario.label(for: category)).tag(scenario)
                        }
                    }
                    .onChange(of: growthRateScenario) { _, newScenario in
                        if let percent = newScenario.percent(for: category) {
                            growthRatePercent = percent
                        }
                    }

                    HStack {
                        ClearablePercentField(placeholder: "7.0", value: $growthRatePercent)
                            .onChange(of: growthRatePercent) { _, newValue in
                                growthRateScenario = GrowthRateScenario.matching(percent: newValue, for: category)
                            }
                        Text("%")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(category == .realEstate ? "Expected annual appreciation rate" : "Expected annual growth rate")
                } footer: {
                    Text(category == .realEstate
                         ? "How much the property's value is expected to grow per year until it's sold."
                         : "How much this account is expected to grow per year, on average.")
                }

                if category == .stocks {
                    Section {
                        Picker("Gain Estimate", selection: $gainScenario) {
                            ForEach(GainScenario.allCases) { scenario in
                                Text(scenario.label).tag(scenario)
                            }
                        }
                        .onChange(of: gainScenario) { _, newScenario in
                            if let percent = newScenario.percent {
                                gainFractionPercent = percent
                            }
                        }

                        if gainScenario == .custom {
                            HStack {
                                Text("Custom gain")
                                Spacer()
                                ClearablePercentField(placeholder: "50", value: $gainFractionPercent, decimals: 0)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 60)
                                Text("%")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("Estimated gain")
                    } footer: {
                        Text("Rough estimate of how much of this balance is investment gain vs. your original cost basis. Used to approximate capital gains tax when this account is drawn down. \"Realistic\" (50%) is a reasonable default if you're not sure.")
                    }
                }

                if category == .realEstate {
                    Section {
                        LiveCurrencyField(placeholder: "Mortgage Balance", value: $mortgageBalance)
                        Stepper("Years Left on Mortgage: \(mortgageYearsRemaining)", value: $mortgageYearsRemaining, in: 0...40)
                    } header: {
                        Text("Mortgage")
                    } footer: {
                        Text("Used to estimate how much equity you'd have if you sold (a straight-line payoff estimate, not your actual amortization schedule). This is also used to show your current equity, not just the raw property value.")
                    }

                    Section {
                        Picker("Do you plan to sell it?", selection: $saleChoice) {
                            ForEach(SaleChoice.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        if saleChoice == .yes {
                            Stepper("Sell in \(String(plannedSaleYear))", value: $plannedSaleYear, in: saleYearRange)
                        }
                    } header: {
                        Text("Do you plan to sell it?")
                    } footer: {
                        Text(saleChoice == .yes
                             ? "The plan sells it that year: it pays off the mortgage and the rest becomes money you can spend. Until then it isn't counted as spendable."
                             : "Not sure is fine. The plan keeps the home. You can try selling it as a what-if on the Plan tab, without changing your plan.")
                    }
                }

                if category == .retirement401k {
                    Section {
                        Toggle("Draw from it before 60", isOn: $drawEarly)
                        if drawEarly {
                            Stepper("Starting in \(String(earlyAccessYear))", value: $earlyAccessYear, in: saleYearRange)
                        }
                    } header: {
                        Text("Early withdrawals")
                    } footer: {
                        Text("Usually a 401(k) can't be touched until 60. Drawing earlier costs a 10% penalty plus income tax, which the plan includes. Otty suggests this only to bridge a gap.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OttyBackgroundView())
            .tint(OttyTheme.primary)
            .navigationTitle(isEditing ? "Edit asset" : "Add asset")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
            .onAppear { populateIfEditing() }
        }
    }

    private func populateIfEditing() {
        if case .edit(let asset) = context {
            name = asset.name
            category = asset.category
            balance = asset.balance
            growthRatePercent = asset.annualGrowthRate * 100
            growthRateScenario = GrowthRateScenario.matching(percent: asset.annualGrowthRate * 100, for: asset.category)
            gainFractionPercent = asset.gainFraction * 100
            gainScenario = GainScenario.matching(percent: asset.gainFraction * 100)
            ownerID = asset.ownerID
            mortgageBalance = asset.mortgageBalance
            mortgageYearsRemaining = asset.mortgageYearsRemaining
            plannedSaleYear = asset.plannedSaleYear ?? min(saleYearRange.lowerBound + 10, saleYearRange.upperBound)
            saleChoice = asset.plannedSaleYear == nil ? .notSure : .yes
            drawEarly = asset.plannedEarlyAccessYear != nil
            earlyAccessYear = asset.plannedEarlyAccessYear ?? saleYearRange.lowerBound
        } else {
            growthRatePercent = category.defaultGrowthRate * 100
            growthRateScenario = .realistic
            ownerID = viewModel.profile.household.people.first?.id
            plannedSaleYear = min(saleYearRange.lowerBound + 10, saleYearRange.upperBound)
            saleChoice = .notSure
        }
    }

    private func save() {
        let assetID: UUID = {
            if case .edit(let existing) = context { return existing.id }
            return UUID()
        }()

        // Clamp to sane bounds — negative balances, mortgages, or a gain fraction
        // outside 0-100% would produce nonsensical downstream math (e.g. a negative
        // "tax", or a mortgage payoff larger than the property is worth).
        let clampedBalance = max(balance, 0)
        let clampedGainFraction = min(max(gainFractionPercent, 0), 100) / 100
        let clampedMortgageBalance = max(mortgageBalance, 0)

        let asset = Asset(
            id: assetID,
            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? defaultName : name,
            category: category,
            balance: clampedBalance,
            annualGrowthRate: growthRatePercent / 100,
            ownerID: viewModel.profile.household.type == .couple ? ownerID : viewModel.profile.household.people.first?.id,
            gainFraction: clampedGainFraction,
            mortgageBalance: category == .realEstate ? clampedMortgageBalance : 0,
            mortgageYearsRemaining: category == .realEstate ? mortgageYearsRemaining : 0,
            plannedSaleYear: category == .realEstate && saleChoice == .yes ? plannedSaleYear : nil,
            plannedEarlyAccessYear: category == .retirement401k && drawEarly ? earlyAccessYear : nil
        )

        if case .edit = context, let index = viewModel.profile.assets.firstIndex(where: { $0.id == asset.id }) {
            viewModel.profile.assets[index] = asset
        } else {
            viewModel.profile.assets.append(asset)
        }
        viewModel.notifyDataChanged()
        viewModel.save()
        dismiss()
    }
}
