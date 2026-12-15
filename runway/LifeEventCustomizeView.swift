import SwiftUI

/// The monetary customization form for a life event. Serves two modes:
/// creating a brand-new event from a template (existingEvent == nil), or
/// editing/deleting an already-placed one (existingEvent set). Since the
/// drag-and-drop timeline itself isn't built yet, this form also includes
/// a year stepper — the only way to place an event for now. Once the
/// timeline exists, placement becomes a drag gesture and this field
/// becomes secondary, shown read-only with a hint to drag instead (as
/// already planned for the edit case).
///
/// Which sections show at all is template-aware: inheritance hides the
/// ongoing-changes section and the duration control entirely (it's purely
/// a one-time windfall), and its one-time amount is a plain positive
/// figure rather than a signed +/− row. Sell Real Estate shows a property
/// picker whenever the person owns more than one, so the pre-filled
/// equity amount and event name always match the specific property
/// actually being sold.
struct LifeEventCustomizeView: View {
    let template: LifeEventTemplateType
    @Bindable var viewModel: ProfileViewModel
    var existingEvent: LifeEvent?
    var onSave: (LifeEvent) -> Void
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var oneTimeImpact: Double
    @State private var monthlyFixedCostChange: Double
    @State private var monthlyVariableSpendingChange: Double
    @State private var monthlyIncomeChange: Double
    @State private var isDurationIndefinite: Bool
    @State private var durationYears: Int   // only meaningful when NOT indefinite
    @State private var calendarYear: Int
    @State private var selectedAssetID: UUID?
    /// "I expect this" (part of the plan) or "Just exploring" (a what-if only).
    @State private var inPlan: Bool

    init(
        template: LifeEventTemplateType,
        viewModel: ProfileViewModel,
        existingEvent: LifeEvent? = nil,
        onSave: @escaping (LifeEvent) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.template = template
        self.viewModel = viewModel
        self.existingEvent = existingEvent
        self.onSave = onSave
        self.onDelete = onDelete

        let currentYear = Calendar.current.component(.year, from: Date())
        let initialAssetID = existingEvent?.relatedAssetID ?? viewModel.profile.assets.first(where: { $0.category == .realEstate })?.id
        _selectedAssetID = State(initialValue: initialAssetID)
        _name = State(initialValue: existingEvent?.name ?? Self.defaultName(for: template, profile: viewModel.profile, assetID: initialAssetID))
        _oneTimeImpact = State(initialValue: existingEvent?.oneTimeImpact ?? Self.defaultOneTimeImpact(for: template, profile: viewModel.profile, assetID: initialAssetID))
        _monthlyFixedCostChange = State(initialValue: existingEvent?.monthlyFixedCostChange ?? Self.defaultFixedCostChange(for: template))
        _monthlyVariableSpendingChange = State(initialValue: existingEvent?.monthlyVariableSpendingChange ?? 0)
        _monthlyIncomeChange = State(initialValue: existingEvent?.monthlyIncomeChange ?? 0)
        if let existingEvent {
            _isDurationIndefinite = State(initialValue: existingEvent.durationYears == nil)
            _durationYears = State(initialValue: existingEvent.durationYears ?? Self.defaultDuration(for: template))
        } else {
            _isDurationIndefinite = State(initialValue: Self.defaultIsIndefinite(for: template))
            _durationYears = State(initialValue: Self.defaultDuration(for: template))
        }
        _calendarYear = State(initialValue: existingEvent?.calendarYear ?? currentYear + 5)
        _inPlan = State(initialValue: existingEvent?.inPlan ?? true)
    }

    // Only the levers each template is actually about get a non-zero
    // starting value — everything else stays at "no change" so the person
    // isn't stuck editing away amounts they never asked for.
    private static func defaultOneTimeImpact(for template: LifeEventTemplateType, profile: FinancialProfile, assetID: UUID?) -> Double {
        switch template {
        case .move: return -40000
        case .inheritance: return 50000
        case .healthEvent: return -15000
        case .sellRealEstate:
            // Pre-fill with the SPECIFIC selected property's equity
            // (balance minus any mortgage), not just "the first one" —
            // matters once someone owns more than one property.
            guard let asset = profile.assets.first(where: { $0.id == assetID }) else { return 0 }
            return max(asset.balance - asset.mortgageBalance, 0)
        default: return 0
        }
    }

    private static func defaultName(for template: LifeEventTemplateType, profile: FinancialProfile, assetID: UUID?) -> String {
        if template == .sellRealEstate, let asset = profile.assets.first(where: { $0.id == assetID }) {
            return "Sell \(asset.name)"
        }
        return template.displayName
    }

    private static func defaultFixedCostChange(for template: LifeEventTemplateType) -> Double {
        switch template {
        case .kidsCollege: return 2900   // roughly $35K/yr
        default: return 0
        }
    }

    private static func defaultDuration(for template: LifeEventTemplateType) -> Int {
        switch template {
        case .kidsCollege: return 4
        default: return 1
        }
    }

    /// Whether a template's ongoing change is, by default, permanent
    /// (a move's new rent) or naturally time-boxed (college has an actual
    /// end date).
    private static func defaultIsIndefinite(for template: LifeEventTemplateType) -> Bool {
        switch template {
        case .kidsCollege: return false
        default: return true
        }
    }

    private var isEditing: Bool { existingEvent != nil }
    private var isOneTimeImpactPositiveOnly: Bool { template.oneTimeImpactSign == .positiveOnly }
    private var realEstateAssets: [Asset] { viewModel.profile.assets.filter { $0.category == .realEstate } }

    /// The person's actual, current monthly fixed costs and variable
    /// spending, as entered in onboarding — the baseline Move's absolute
    /// fields are pre-filled from and computed against.
    private var currentMonthlyFixedCosts: Double {
        viewModel.profile.spending.fixedExpenses.reduce(0) { $0 + $1.monthlyAmount }
    }
    private var currentMonthlyVariableSpending: Double {
        viewModel.profile.spending.variableMonthlySpending
    }

    /// Wraps the true, underlying delta state (monthlyFixedCostChange) as
    /// an absolute new-amount value for Move's UI — reading adds the
    /// current baseline, writing converts back to a delta. No separate
    /// state needed; monthlyFixedCostChange stays the single source of
    /// truth that actually gets saved.
    private var absoluteFixedCostBinding: Binding<Double> {
        Binding(
            get: { currentMonthlyFixedCosts + monthlyFixedCostChange },
            set: { monthlyFixedCostChange = $0 - currentMonthlyFixedCosts }
        )
    }
    private var absoluteVariableSpendingBinding: Binding<Double> {
        Binding(
            get: { currentMonthlyVariableSpending + monthlyVariableSpendingChange },
            set: { monthlyVariableSpendingChange = $0 - currentMonthlyVariableSpending }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 10) {
                        Text(existingEvent?.icon ?? template.defaultIcon)
                            .font(.system(size: 26))
                        TextField("Event name", text: $name)
                            .font(.system(size: 19, weight: .bold, design: .serif))
                            .foregroundStyle(OttyTheme.textPrimary)
                    }

                    if template == .sellRealEstate, realEstateAssets.count > 1 {
                        sectionCard(title: "Which property") {
                            Picker("Property", selection: $selectedAssetID) {
                                ForEach(realEstateAssets) { asset in
                                    Text(asset.name).tag(asset.id as UUID?)
                                }
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: selectedAssetID) { _, newID in
                                oneTimeImpact = Self.defaultOneTimeImpact(for: template, profile: viewModel.profile, assetID: newID)
                                name = Self.defaultName(for: template, profile: viewModel.profile, assetID: newID)
                            }
                        }
                    }

                    sectionCard(title: "One-time impact") {
                        if isOneTimeImpactPositiveOnly {
                            HStack(spacing: 10) {
                                Text("Amount")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(OttyTheme.textPrimary)
                                Spacer()
                                LiveCurrencyField(placeholder: "0", value: $oneTimeImpact)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 12)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .frame(width: 140)
                            }
                        } else {
                            SignedMonthlyAmountRow(label: "Cost or windfall", unitSuffix: "", value: $oneTimeImpact)
                        }
                    }

                    if template.allowsOngoingChanges {
                        sectionCard(title: "Ongoing changes") {
                            if template.usesAbsoluteOngoingValues {
                                absoluteAmountRow(
                                    label: "New monthly fixed costs (rent/mortgage, etc.)",
                                    currentValue: currentMonthlyFixedCosts,
                                    value: absoluteFixedCostBinding
                                )
                                Divider()
                                absoluteAmountRow(
                                    label: "New monthly variable spending",
                                    currentValue: currentMonthlyVariableSpending,
                                    value: absoluteVariableSpendingBinding
                                )
                                Divider()
                                SignedMonthlyAmountRow(label: "Income", unitSuffix: "/mo", value: $monthlyIncomeChange)
                            } else {
                                SignedMonthlyAmountRow(label: "Fixed costs", unitSuffix: "/mo", value: $monthlyFixedCostChange)
                                Divider()
                                SignedMonthlyAmountRow(label: "Variable spending", unitSuffix: "/mo", value: $monthlyVariableSpendingChange)
                                Divider()
                                SignedMonthlyAmountRow(label: "Income", unitSuffix: "/mo", value: $monthlyIncomeChange)
                            }
                        }
                    }

                    sectionCard(title: "When") {
                        if isEditing {
                            HStack {
                                Text("Year placed")
                                    .font(.system(size: 13))
                                    .foregroundStyle(OttyTheme.textPrimary)
                                Spacer()
                                Text(String(calendarYear))
                                    .font(.system(size: 14, weight: .bold, design: .serif))
                                    .foregroundStyle(OttyTheme.textPrimary)
                            }
                            Text("Drag on the timeline to move it instead.")
                                .font(.system(size: 12))
                                .foregroundStyle(OttyTheme.textSecondary)
                        } else {
                            Stepper(value: $calendarYear, in: (Calendar.current.component(.year, from: Date()))...(Calendar.current.component(.year, from: Date()) + 60)) {
                                Text("Year: \(String(calendarYear))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(OttyTheme.textPrimary)
                            }
                        }
                        if template.allowsDuration {
                            Divider()
                            Picker("Duration", selection: $isDurationIndefinite) {
                                Text("For a limited time").tag(false)
                                Text("Indefinitely").tag(true)
                            }
                            .pickerStyle(.segmented)
                            if !isDurationIndefinite {
                                Stepper(value: $durationYears, in: 1...30) {
                                    Text("Duration: \(durationYears) year\(durationYears == 1 ? "" : "s")")
                                        .font(.system(size: 13))
                                        .foregroundStyle(OttyTheme.textPrimary)
                                }
                            }
                        }
                    }

                    sectionCard(title: "Is this part of your plan?") {
                        Picker("Part of your plan", selection: $inPlan) {
                            Text("I expect this").tag(true)
                            Text("Just exploring").tag(false)
                        }
                        .pickerStyle(.segmented)
                        Text(inPlan
                             ? "Your plan and Home include it."
                             : "Shown dashed on your timeline. Your plan and Home ignore it.")
                            .font(.system(size: 13))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }

                    Button {
                        save()
                    } label: {
                        Text(isEditing ? "Save changes" : (inPlan ? "Add to my plan" : "Add as a what-if"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(OttyTheme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(20)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if let onDelete {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Delete", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func sectionCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OttyTheme.textSecondary)
            content()
        }
        .padding(14)
        .background(OttyTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// A plain, absolute-amount field — no +/− toggle — pre-filled with
    /// what's currently entered elsewhere in the app, with that baseline
    /// shown as context so it's clear what's being changed from.
    @ViewBuilder
    private func absoluteAmountRow(label: String, currentValue: Double, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(OttyTheme.textPrimary)
            HStack(spacing: 8) {
                LiveCurrencyField(placeholder: "0", value: value)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("/mo")
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            Text("Currently \(currentValue.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/mo")
                .font(.system(size: 12))
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    private func save() {
        var event = existingEvent ?? LifeEvent(
            name: name,
            icon: template.defaultIcon,
            templateType: template,
            calendarYear: calendarYear
        )
        event.name = name
        event.calendarYear = calendarYear
        event.durationYears = template.allowsDuration ? (isDurationIndefinite ? nil : durationYears) : nil
        // Positive-only templates (inheritance) are also clamped here as a
        // safeguard — the UI already can't produce a negative value for
        // them, but this keeps the guarantee at the data layer too.
        event.oneTimeImpact = isOneTimeImpactPositiveOnly ? max(oneTimeImpact, 0) : oneTimeImpact
        event.monthlyFixedCostChange = template.allowsOngoingChanges ? monthlyFixedCostChange : 0
        event.monthlyVariableSpendingChange = template.allowsOngoingChanges ? monthlyVariableSpendingChange : 0
        event.monthlyIncomeChange = template.allowsOngoingChanges ? monthlyIncomeChange : 0
        event.relatedAssetID = template == .sellRealEstate ? selectedAssetID : nil
        event.inPlan = inPlan
        onSave(event)
        dismiss()
    }
}
