import SwiftUI

enum ScenarioEditorContext: Identifiable {
    case add
    case edit(LifeScenario)
    /// A suggested fix from a plan tip, opened ready-to-go with real values
    /// already filled in — distinct from .edit because saving this should
    /// always create a NEW scenario, never overwrite an existing one, even
    /// though the wizard displays pre-populated fields either way.
    case prefilled(LifeScenario)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let scenario): return scenario.id.uuidString
        case .prefilled(let scenario): return "prefilled-\(scenario.id.uuidString)"
        }
    }
}

/// A shared way to describe what happens to one EXISTING fixed expense or
/// income source within a scenario: left alone, turned off entirely, or
/// replaced with a new amount. Used for both fixed expenses and income
/// sources in the wizard, since they share the exact same three options.
enum ScenarioItemAdjustment: Equatable {
    case keep
    case remove
    case replace(Double)
}

/// A single existing item's adjustment control — name, current amount, and
/// a Keep/Remove/Replace segmented choice, with an amount field that only
/// appears when Replace is selected. Reused for both income sources and
/// fixed expenses in the wizard.
struct ScenarioItemAdjustmentRow: View {
    let name: String
    let currentAmount: Double
    let periodLabel: String   // "/yr" for income, "/mo" for fixed expenses
    @Binding var adjustment: ScenarioItemAdjustment

    private var selection: Int {
        switch adjustment {
        case .keep: return 0
        case .remove: return 1
        case .replace: return 2
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(name)
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
                Spacer()
                Text("\(currentAmount, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))\(periodLabel)")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            Picker("Adjustment", selection: Binding(
                get: { selection },
                set: { newValue in
                    switch newValue {
                    case 0: adjustment = .keep
                    case 1: adjustment = .remove
                    default: adjustment = .replace(currentAmount)
                    }
                }
            )) {
                Text("Keep").tag(0)
                Text("Remove").tag(1)
                Text("Replace").tag(2)
            }
            .pickerStyle(.segmented)

            if case .replace(let amount) = adjustment {
                HStack(spacing: 4) {
                    LiveCurrencyField(placeholder: "0", value: Binding(
                        get: { amount },
                        set: { adjustment = .replace($0) }
                    ), alwaysClearOnFocus: true)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                    Text(periodLabel)
                        .font(.subheadline)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .padding(.top, 4)
                .transition(.opacity)
            }
        }
        .padding(.vertical, 8)
        .animation(.easeInOut(duration: 0.15), value: selection)
    }
}

/// Multi-step scenario creation/edit flow — name & timing, then income,
/// then spending, then a review before saving. Reached either from "Create
/// a new scenario" in Insights, or from a saved scenario's own detail view
/// via Edit — in both cases ending on that scenario's detail view.
struct ScenarioWizardView: View {
    @Bindable var viewModel: ProfileViewModel
    var context: ScenarioEditorContext
    var onFinished: (LifeScenario) -> Void

    @State private var currentStep: Int = 0
    @State private var goingForward: Bool = true
    @Environment(\.dismiss) private var dismiss

    private let totalSteps = 4

    // Timing
    @State private var name: String = ""
    @State private var startYear: Int = Calendar.current.component(.year, from: Date()) + 1
    @State private var hasEndYear: Bool = false
    @State private var endYear: Int = Calendar.current.component(.year, from: Date()) + 5

    // Income
    @State private var incomeSourceAdjustments: [UUID: ScenarioItemAdjustment] = [:]
    @State private var newIncomeSources: [ScenarioIncomeAdjustment] = []

    // Spending
    @State private var changesVariableSpending: Bool = false
    @State private var newVariableSpending: Double = 0
    @State private var fixedExpenseAdjustments: [UUID: ScenarioItemAdjustment] = [:]

    private var isEditing: Bool {
        if case .edit = context { return true }
        return false
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var yearRange: ClosedRange<Int> {
        currentYear...(currentYear + viewModel.profile.household.totalPlanYears)
    }

    private var canFinish: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                OttyBackgroundView()

                VStack(spacing: 0) {
                    OttyStepProgressBar(totalSteps: totalSteps, currentStep: currentStep)
                        .padding(.horizontal, 24)
                        .padding(.top, 12)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(stepTitle)
                            .font(OttyTheme.headline(26))
                            .foregroundStyle(OttyTheme.textPrimary)
                        Text(stepSubtitle)
                            .font(.system(size: 14))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                    stepContent
                        .id(currentStep)
                        .transition(.asymmetric(
                            insertion: .move(edge: goingForward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: goingForward ? .leading : .trailing).combined(with: .opacity)
                        ))
                        .animation(.easeInOut(duration: 0.4), value: currentStep)
                        .frame(maxHeight: .infinity)

                    HStack {
                        if currentStep > 0 {
                            Button {
                                goingForward = false
                                withAnimation(.easeInOut(duration: 0.4)) {
                                    currentStep -= 1
                                }
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(OttyTheme.primary)
                        }
                        Spacer()
                        Button {
                            if currentStep == totalSteps - 1 {
                                finish()
                            } else {
                                goingForward = true
                                withAnimation(.easeInOut(duration: 0.4)) {
                                    currentStep += 1
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(currentStep == totalSteps - 1 ? "Save scenario" : "Next")
                                if currentStep < totalSteps - 1 {
                                    Image(systemName: "chevron.right")
                                }
                            }
                            .frame(minWidth: 130)
                        }
                        .buttonStyle(.ottyPrimary)
                        .disabled(currentStep == 0 && !canFinish)
                    }
                    .padding(24)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
            .onAppear { populateIfEditing() }
        }
    }

    private var stepContent: some View {
        Group {
            switch currentStep {
            case 0: timingStep
            case 1: incomeStep
            case 2: spendingStep
            default: reviewStep
            }
        }
    }

    private var stepTitle: String {
        switch currentStep {
        case 0: return "Name & timing"
        case 1: return "Income"
        case 2: return "Spending"
        default: return "Review"
        }
    }

    private var stepSubtitle: String {
        switch currentStep {
        case 0: return "What are you exploring, and when does it happen?"
        case 1: return "Adjust your existing income, or add something new."
        case 2: return "Adjust your existing spending, or set a new baseline."
        default: return "Here's what this scenario changes."
        }
    }

    // MARK: - Step 0: Timing

    private var timingStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Name").ottyEyebrow()
                    TextField("e.g. Move to Portugal, Career break", text: $name)
                        .font(.system(size: 16))
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .background(OttyTheme.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(OttyTheme.textSecondary.opacity(0.2), lineWidth: 1)
                        )
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("When").ottyEyebrow()
                    Stepper("Starts in \(String(startYear))", value: $startYear, in: yearRange)
                        .onChange(of: startYear) { _, newStart in
                            if hasEndYear && endYear < newStart {
                                endYear = newStart
                            }
                        }
                    Toggle("This is temporary", isOn: $hasEndYear.animation())
                        .tint(OttyTheme.primary)
                    if hasEndYear {
                        Stepper("Ends in \(String(endYear))", value: $endYear, in: startYear...yearRange.upperBound)
                    }
                    Text(hasEndYear
                         ? "Your plan follows these changes from \(String(startYear)) through \(String(endYear)), then reverts to normal."
                         : "Your plan follows these changes starting \(String(startYear)), permanently.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()
            }
            .padding()
        }
    }

    // MARK: - Step 1: Income

    private var incomeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !viewModel.profile.incomeSources.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your existing income").ottyEyebrow()
                        ForEach(viewModel.profile.incomeSources) { source in
                            ScenarioItemAdjustmentRow(
                                name: source.name,
                                currentAmount: source.annualAmount,
                                periodLabel: "/yr",
                                adjustment: Binding(
                                    get: { incomeSourceAdjustments[source.id] ?? .keep },
                                    set: { incomeSourceAdjustments[source.id] = $0 }
                                )
                            )
                            if source.id != viewModel.profile.incomeSources.last?.id {
                                Divider()
                            }
                        }
                    }
                    .ottyCard()
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("New income for this scenario").ottyEyebrow()

                    ForEach($newIncomeSources) { $source in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("e.g. Remote freelance work", text: $source.label)
                                .foregroundStyle(OttyTheme.textPrimary)
                            HStack(spacing: 4) {
                                LiveCurrencyField(placeholder: "0", value: $source.annualAmount)
                                    .font(.system(size: 18, weight: .semibold, design: .serif))
                                    .foregroundStyle(OttyTheme.numberAccent)
                                Text("/yr")
                                    .font(.subheadline)
                                    .foregroundStyle(OttyTheme.textSecondary)
                            }
                        }
                        Divider()
                    }

                    Button {
                        newIncomeSources.append(ScenarioIncomeAdjustment(label: "", annualAmount: 0))
                    } label: {
                        Label("Add new income", systemImage: "plus")
                    }
                    .foregroundStyle(OttyTheme.primary)
                }
                .ottyCard()
            }
            .padding()
        }
    }

    // MARK: - Step 2: Spending

    private var spendingStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Variable spending").ottyEyebrow()
                    Toggle("Set a new monthly baseline", isOn: $changesVariableSpending.animation())
                        .tint(OttyTheme.primary)
                    if changesVariableSpending {
                        HStack(spacing: 4) {
                            LiveCurrencyField(placeholder: "0", value: $newVariableSpending)
                                .font(.system(size: 22, weight: .bold, design: .serif))
                                .foregroundStyle(OttyTheme.numberAccent)
                            Text("/mo")
                                .font(.subheadline)
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                    }
                    Text("Your current baseline is \(viewModel.profile.spending.variableMonthlySpending, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))/mo.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                if !viewModel.profile.spending.fixedExpenses.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your existing fixed expenses").ottyEyebrow()
                        ForEach(viewModel.profile.spending.fixedExpenses) { expense in
                            ScenarioItemAdjustmentRow(
                                name: expense.name,
                                currentAmount: expense.monthlyAmount,
                                periodLabel: "/mo",
                                adjustment: Binding(
                                    get: { fixedExpenseAdjustments[expense.id] ?? .keep },
                                    set: { fixedExpenseAdjustments[expense.id] = $0 }
                                )
                            )
                            if expense.id != viewModel.profile.spending.fixedExpenses.last?.id {
                                Divider()
                            }
                        }
                    }
                    .ottyCard()
                }
            }
            .padding()
        }
    }

    // MARK: - Step 3: Review

    private var reviewChanges: [String] {
        var lines: [String] = []

        for source in viewModel.profile.incomeSources {
            switch incomeSourceAdjustments[source.id] ?? .keep {
            case .keep: break
            case .remove: lines.append("Remove income: \(source.name)")
            case .replace(let amount): lines.append("\(source.name) becomes \(amount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/yr")
            }
        }
        for source in newIncomeSources where !source.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("New income: \(source.label) (\(source.annualAmount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/yr)")
        }
        if changesVariableSpending {
            lines.append("Variable spending becomes \(newVariableSpending.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/mo")
        }
        for expense in viewModel.profile.spending.fixedExpenses {
            switch fixedExpenseAdjustments[expense.id] ?? .keep {
            case .keep: break
            case .remove: lines.append("Remove expense: \(expense.name)")
            case .replace(let amount): lines.append("\(expense.name) becomes \(amount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/mo")
            }
        }
        return lines
    }

    private var reviewStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name.isEmpty ? "Untitled scenario" : name)
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text(hasEndYear ? "\(String(startYear))–\(String(endYear))" : "Starting \(String(startYear))")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("What changes").ottyEyebrow()
                    if reviewChanges.isEmpty {
                        Text("Nothing changed yet — go back and adjust something to see its effect.")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    } else {
                        ForEach(reviewChanges, id: \.self) { line in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 5))
                                    .foregroundStyle(OttyTheme.primary)
                                    .padding(.top, 6)
                                Text(line)
                                    .font(.subheadline)
                                    .foregroundStyle(OttyTheme.textPrimary)
                            }
                        }
                    }
                }
                .ottyCard()
            }
            .padding()
        }
    }

    // MARK: - Populate / Save

    private func populateIfEditing() {
        let scenario: LifeScenario?
        switch context {
        case .edit(let s), .prefilled(let s):
            scenario = s
        case .add:
            scenario = nil
        }
        guard let scenario else { return }
        name = scenario.name
        startYear = scenario.startYear
        if let end = scenario.endYear {
            hasEndYear = true
            endYear = end
        }
        for id in scenario.removedIncomeSourceIDs {
            incomeSourceAdjustments[id] = .remove
        }
        for (id, amount) in scenario.incomeSourceOverrides {
            incomeSourceAdjustments[id] = .replace(amount)
        }
        newIncomeSources = scenario.newIncomeSources
        if let spending = scenario.newMonthlyVariableSpending {
            changesVariableSpending = true
            newVariableSpending = spending
        }
        for id in scenario.removedFixedExpenseIDs {
            fixedExpenseAdjustments[id] = .remove
        }
        for (id, amount) in scenario.fixedExpenseOverrides {
            fixedExpenseAdjustments[id] = .replace(amount)
        }
    }

    private func finish() {
        let scenarioID: UUID = {
            if case .edit(let existing) = context { return existing.id }
            return UUID()
        }()

        var removedIncomeSourceIDs: Set<UUID> = []
        var incomeSourceOverrides: [UUID: Double] = [:]
        for (id, adjustment) in incomeSourceAdjustments {
            switch adjustment {
            case .keep: break
            case .remove: removedIncomeSourceIDs.insert(id)
            case .replace(let amount): incomeSourceOverrides[id] = amount
            }
        }

        var removedFixedExpenseIDs: Set<UUID> = []
        var fixedExpenseOverrides: [UUID: Double] = [:]
        for (id, adjustment) in fixedExpenseAdjustments {
            switch adjustment {
            case .keep: break
            case .remove: removedFixedExpenseIDs.insert(id)
            case .replace(let amount): fixedExpenseOverrides[id] = amount
            }
        }

        let cleanedNewIncomeSources = newIncomeSources.filter { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        let scenario = LifeScenario(
            id: scenarioID,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            startYear: startYear,
            endYear: hasEndYear ? endYear : nil,
            removedFixedExpenseIDs: removedFixedExpenseIDs,
            fixedExpenseOverrides: fixedExpenseOverrides,
            removedIncomeSourceIDs: removedIncomeSourceIDs,
            incomeSourceOverrides: incomeSourceOverrides,
            newMonthlyVariableSpending: changesVariableSpending ? max(newVariableSpending, 0) : nil,
            newIncomeSources: cleanedNewIncomeSources
        )

        if case .edit = context, let index = viewModel.profile.savedLifeScenarios.firstIndex(where: { $0.id == scenario.id }) {
            viewModel.profile.savedLifeScenarios[index] = scenario
        } else {
            viewModel.profile.savedLifeScenarios.append(scenario)
        }
        viewModel.notifyDataChanged()
        viewModel.save()
        onFinished(scenario)
    }
}
