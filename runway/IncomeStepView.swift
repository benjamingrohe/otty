import SwiftUI

enum IncomeSheetContext: Identifiable {
    case add
    case edit(IncomeSource)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let source): return source.id.uuidString
        }
    }
}

struct IncomeStepView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var sheetContext: IncomeSheetContext? = nil

    var body: some View {
        List {
            Button {
                sheetContext = .add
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
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))

            if viewModel.profile.incomeSources.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("No income sources yet")
                    } icon: {
                        OttyMascotEmptyStateImage(size: 60)
                    }
                } description: {
                    Text("Add Social Security, pensions, rental income, or any other income you expect.")
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(viewModel.profile.incomeSources) { source in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(OttyTheme.textPrimary)
                        Text(detailText(for: source))
                            .font(.subheadline)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ottyCard()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        sheetContext = .edit(source)
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            deleteSource(source)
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
            AddIncomeSheet(viewModel: viewModel, context: context)
        }
    }

    private func deleteSource(_ source: IncomeSource) {
        viewModel.profile.incomeSources.removeAll { $0.id == source.id }
        viewModel.notifyDataChanged()
        viewModel.save()
    }

    private func detailText(for source: IncomeSource) -> String {
        let amountText = source.annualAmount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))
        var text = "\(amountText)/yr · starts age \(source.startAge)"
        if let end = source.endAge {
            text += " · ends age \(end)"
        }
        if source.incomeType == .socialSecurity, let claimAge = source.socialSecurityClaimingAge {
            text += " · claiming at \(claimAge.rawValue)"
        }
        if viewModel.profile.household.type == .couple {
            text += " · \(viewModel.profile.ownerName(for: source.ownerID))"
        }
        return text
    }
}

struct AddIncomeSheet: View {
    @Bindable var viewModel: ProfileViewModel
    var context: IncomeSheetContext
    @Environment(\.dismiss) private var dismiss

    @State private var incomeType: IncomeType = .general
    @State private var name: String = ""
    @State private var annualAmount: Double = 0
    @State private var startAge: Int = 65
    @State private var hasEndAge: Bool = false
    @State private var endAge: Int = 67
    @State private var ownerID: UUID? = nil
    @State private var continuesAfterRetirement: Bool = false

    // Social Security specific state
    @State private var fraMonthlyBenefit: Double = 0
    @State private var claimingAge: SocialSecurityClaimingAge = .fullRetirementAge

    private var isEditing: Bool {
        if case .edit = context { return true }
        return false
    }

    /// Only true when there's at least one OTHER general-type income
    /// source already saved — this is what gates whether the
    /// "continues after retirement" toggle is shown at all. The first
    /// general source someone ever adds never sees this; it only becomes
    /// relevant once there's genuine ambiguity to resolve.
    private var otherGeneralIncomeSourcesExist: Bool {
        let currentID: UUID? = {
            if case .edit(let source) = context { return source.id }
            return nil
        }()
        return viewModel.profile.incomeSources.contains { $0.incomeType == .general && $0.id != currentID }
    }

    private var computedSocialSecurityAnnualAmount: Double {
        isSpain
            ? fraMonthlyBenefit * viewModel.profile.country.publicPensionPaymentsPerYear
            : fraMonthlyBenefit * 12 * claimingAge.benefitMultiplier
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Type") {
                    Picker("Type", selection: $incomeType) {
                        ForEach(IncomeType.allCases) { type in
                            Text(type == .socialSecurity ? viewModel.profile.country.publicPensionName : type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(isEditing) // don't allow switching type mid-edit, to keep logic simple
                }

                if incomeType == .socialSecurity {
                    socialSecuritySection
                } else {
                    generalSection
                }

                if viewModel.profile.household.type == .couple {
                    Section("Belongs to") {
                        Picker("Owner", selection: $ownerID) {
                            Text("Joint").tag(UUID?.none)
                            ForEach(viewModel.profile.household.people) { person in
                                Text(person.name).tag(UUID?.some(person.id))
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OttyBackgroundView())
            .tint(OttyTheme.primary)
            .navigationTitle(isEditing ? "Edit income" : "Add income")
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

    // MARK: - Sections

    private var generalSection: some View {
        Group {
            Section("Name") {
                TextField("e.g. Rental Income, Pension", text: $name)
                    .foregroundStyle(OttyTheme.textPrimary)
            }

            Section("Annual amount") {
                LiveCurrencyField(placeholder: "Amount", value: $annualAmount)
            }

            Section("Timing") {
                Stepper("Starts at Age \(startAge)", value: $startAge, in: 18...100)
                    .onChange(of: startAge) { _, newStart in
                        if endAge < newStart {
                            endAge = newStart
                        }
                    }
                Toggle("Has an end age", isOn: $hasEndAge)
                if hasEndAge {
                    Stepper("Ends at Age \(endAge)", value: $endAge, in: startAge...110)
                }
            }

            if otherGeneralIncomeSourcesExist {
                Section {
                    Toggle("Continues even after I retire", isOn: $continuesAfterRetirement)
                } footer: {
                    Text("Turn this on for income that keeps coming in regardless of whether you're working — a pension already in payout, rental income, and similar. Leave it off for income tied to a job.")
                }
            }
        }
    }

    private var isSpain: Bool { viewModel.profile.country == .spain }

    private var socialSecuritySection: some View {
        Group {
            Section {
                LiveCurrencyField(placeholder: "Monthly Benefit", value: $fraMonthlyBenefit)
            } header: {
                Text(isSpain ? "Expected monthly pension (gross)" : "Estimated Monthly Benefit at Full Retirement Age (67)")
            } footer: {
                Text(isSpain
                     ? "Use the estimate from the Seguridad Social simulator (Tu Seguridad Social). Paid 14 times a year, from the ordinary retirement age of 67."
                     : "Use the estimate from your Social Security statement (ssa.gov/myaccount). This assumes Full Retirement Age of 67, accurate for anyone born 1960 or later.")
            }

            if !isSpain {
            Section {
                Picker("Claiming Age", selection: $claimingAge) {
                    ForEach(SocialSecurityClaimingAge.allCases) { age in
                        Text(age.label).tag(age)
                    }
                }
                .pickerStyle(.inline)
            } header: {
                Text("When will you start claiming?")
            }
            }

            Section {
                HStack {
                    Text("Resulting annual benefit")
                    Spacer()
                    Text(computedSocialSecurityAnnualAmount, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                        .font(.headline)
                }
            } footer: {
                Text("This is a standard actuarial estimate, not an official SSA calculation — treat it as a planning approximation.")
            }
        }
    }

    // MARK: - Populate / Save

    private func populateIfEditing() {
        if case .edit(let source) = context {
            incomeType = source.incomeType
            name = source.name
            annualAmount = source.annualAmount
            ownerID = source.ownerID
            startAge = source.startAge
            continuesAfterRetirement = source.continuesAfterRetirement
            if let end = source.endAge {
                hasEndAge = true
                endAge = end
            }
            if let fra = source.socialSecurityFRAMonthlyBenefit {
                fraMonthlyBenefit = fra
            }
            if let claim = source.socialSecurityClaimingAge {
                claimingAge = claim
            }
        } else {
            startAge = viewModel.profile.household.people.first?.currentAge ?? 65
            ownerID = viewModel.profile.household.people.first?.id
        }
    }

    private func save() {
        let sourceID: UUID = {
            if case .edit(let existing) = context { return existing.id }
            return UUID()
        }()

        let source: IncomeSource

        if incomeType == .socialSecurity {
            let clampedFRABenefit = max(fraMonthlyBenefit, 0)
            source = IncomeSource(
                id: sourceID,
                name: name.isEmpty ? viewModel.profile.country.publicPensionName : name,
                annualAmount: max(isSpain ? clampedFRABenefit * viewModel.profile.country.publicPensionPaymentsPerYear : clampedFRABenefit * 12 * claimingAge.benefitMultiplier, 0),
                ownerID: viewModel.profile.household.type == .couple ? ownerID : viewModel.profile.household.people.first?.id,
                startAge: isSpain ? SocialSecurityClaimingAge.fullRetirementAge.rawValue : claimingAge.rawValue,
                endAge: nil,
                incomeType: .socialSecurity,
                socialSecurityFRAMonthlyBenefit: clampedFRABenefit,
                socialSecurityClaimingAge: isSpain ? .fullRetirementAge : claimingAge
            )
        } else {
            source = IncomeSource(
                id: sourceID,
                name: name.isEmpty ? "Income" : name,
                annualAmount: max(annualAmount, 0),
                ownerID: viewModel.profile.household.type == .couple ? ownerID : viewModel.profile.household.people.first?.id,
                startAge: startAge,
                endAge: hasEndAge ? endAge : nil,
                incomeType: .general,
                continuesAfterRetirement: continuesAfterRetirement
            )
        }

        if case .edit = context, let index = viewModel.profile.incomeSources.firstIndex(where: { $0.id == source.id }) {
            viewModel.profile.incomeSources[index] = source
        } else {
            viewModel.profile.incomeSources.append(source)
        }
        viewModel.notifyDataChanged()
        viewModel.save()
        dismiss()
    }
}
