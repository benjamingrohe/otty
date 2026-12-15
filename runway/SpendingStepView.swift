import SwiftUI
import UIKit

enum FixedExpenseSheetContext: Identifiable {
    case add
    case edit(FixedExpense)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let expense): return expense.id.uuidString
        }
    }
}

struct SpendingStepView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var expenseSheetContext: FixedExpenseSheetContext? = nil

    private var variableSpendingBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.spending.variableMonthlySpending },
            set: { viewModel.profile.spending.variableMonthlySpending = max($0, 0) }
        )
    }

    var body: some View {
        List {
            // Variable spending — the one input every user has, shown first
            VStack(alignment: .leading, spacing: 8) {
                Text("Monthly variable spending").ottyEyebrow()
                LiveCurrencyField(placeholder: "0", value: variableSpendingBinding)
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("Groceries, dining out, entertainment — everything that varies. This is the only number you'll update during your monthly check-in.")
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            .ottyCard()
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 6, trailing: 24))

            // Fixed expenses — optional, so it comes second. No empty state
            // when there's nothing yet; the dashed button below already
            // communicates "add one here" on its own.
            Button {
                expenseSheetContext = .add
            } label: {
                Label("Add fixed expense", systemImage: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(OttyTheme.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    .allowsHitTesting(false)
            )
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 24, bottom: 8, trailing: 24))

            ForEach(viewModel.profile.spending.fixedExpenses) { expense in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(expense.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(OttyTheme.textPrimary)
                        Text(expenseDetailText(for: expense))
                            .font(.subheadline)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(expense.monthlyAmount, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()
                .contentShape(Rectangle())
                .onTapGesture {
                    expenseSheetContext = .edit(expense)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 6, trailing: 24))
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        deleteExpense(expense)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(OttyTheme.warning)
                }
            }

            // Total summary — now in a matching card, so it visually pairs
            // with Variable Spending above instead of floating separately.
            VStack(alignment: .leading, spacing: 8) {
                Text("Total spending").ottyEyebrow()
                HStack(alignment: .firstTextBaseline, spacing: 24) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.profile.spending.currentAnnualSpending / 12, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                            .font(.system(size: 26, weight: .bold, design: .serif))
                            .foregroundStyle(OttyTheme.numberAccent)
                        Text("per month")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.profile.spending.currentAnnualSpending, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                            .font(.system(size: 26, weight: .bold, design: .serif))
                            .foregroundStyle(OttyTheme.numberAccent)
                        Text("per year")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
                Text("Fixed costs + variable spending, added up.")
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            .ottyCard()
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 8, trailing: 24))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(OttyBackgroundView())
        .scrollDismissesKeyboard(.immediately)
        .simultaneousGesture(
            TapGesture().onEnded {
                hideKeyboard()
            }
        )
        .tint(OttyTheme.primary)
        .sheet(item: $expenseSheetContext) { context in
            AddFixedExpenseSheet(viewModel: viewModel, context: context)
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func deleteExpense(_ expense: FixedExpense) {
        viewModel.profile.spending.fixedExpenses.removeAll { $0.id == expense.id }
        viewModel.save()
    }

    private func expenseDetailText(for expense: FixedExpense) -> String {
        var text = expense.inflatesOverTime ? "Rises with inflation" : "Fixed amount"
        if let end = expense.endAge {
            text += " · ends at age \(end)"
        }
        return text
    }
}

struct AddFixedExpenseSheet: View {
    @Bindable var viewModel: ProfileViewModel
    var context: FixedExpenseSheetContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var amount: Double = 0
    @State private var hasEndAge = false
    @State private var endAge: Int = 90
    @State private var inflates = true

    private var isEditing: Bool {
        if case .edit = context { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Rent, Electricity, Car Payment", text: $name)
                        .foregroundStyle(OttyTheme.textPrimary)
                }

                Section("Monthly amount") {
                    LiveCurrencyField(placeholder: "Amount", value: $amount)
                }

                Section {
                    Toggle("Increases with inflation", isOn: $inflates)
                } footer: {
                    Text("Rent and utilities typically rise with inflation. A fixed-rate mortgage payment usually doesn't.")
                }

                Section {
                    Toggle("Has an end date", isOn: $hasEndAge)
                    if hasEndAge {
                        Stepper("Ends at age \(endAge)", value: $endAge, in: 18...110)
                    }
                } footer: {
                    Text("For something like a mortgage that will be paid off before the end of your plan.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(OttyBackgroundView())
            .tint(OttyTheme.primary)
            .navigationTitle(isEditing ? "Edit expense" : "Add expense")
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
        guard case .edit(let expense) = context else { return }
        name = expense.name
        amount = expense.monthlyAmount
        hasEndAge = expense.endAge != nil
        endAge = expense.endAge ?? 90
        inflates = expense.inflatesOverTime
    }

    private func save() {
        let expenseID: UUID = {
            if case .edit(let existing) = context { return existing.id }
            return UUID()
        }()

        let expense = FixedExpense(
            id: expenseID,
            name: name.isEmpty ? "Fixed Expense" : name,
            monthlyAmount: max(amount, 0),
            endAge: hasEndAge ? endAge : nil,
            inflatesOverTime: inflates
        )

        if case .edit = context, let index = viewModel.profile.spending.fixedExpenses.firstIndex(where: { $0.id == expense.id }) {
            viewModel.profile.spending.fixedExpenses[index] = expense
        } else {
            viewModel.profile.spending.fixedExpenses.append(expense)
        }
        viewModel.save()
        dismiss()
    }
}
