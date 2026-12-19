import SwiftUI
import WidgetKit

// MARK: - The spending log, as the app sees it

/// What the person logged during the week. The data lives in the shared App Group file, so taps on the
/// widget show up here too: call reload() when the app comes back to the foreground.
@Observable
final class SpendLog {
    private(set) var entries: [SpendEntry] = []

    init() { reload() }

    func reload() {
        let fresh = OttySharedStore.loadEntries()
        if fresh != entries { entries = fresh }
    }

    func add(_ amount: Double) {
        guard amount > 0 else { return }
        OttySharedStore.addEntry(amount: amount)
        reload()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func delete(_ id: UUID) {
        OttySharedStore.deleteEntry(id: id)
        reload()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func week(monthlyDayToDay: Double, now: Date = Date()) -> WeekSummary {
        WeekSummary.make(entries: entries, monthlyDayToDay: monthlyDayToDay, now: now)
    }

    func entries(in week: WeekSummary) -> [SpendEntry] {
        entries.filter { $0.date >= week.weekStart && $0.date < week.weekEnd }.sorted { $0.date > $1.date }
    }

    func total(forMonth monthKey: String) -> Double {
        WeekSummary.total(entries: entries, monthKey: monthKey)
    }
}

// MARK: - Plan status for the widget

extension OttyPlanSnapshot {
    init(summary: PlanStateSummary, goal: RetirementGoal) {
        let card = PlanStateCard(summary: summary, goal: goal)
        switch summary.state {
        case .comfortable, .bridgeableGap: tone = .good
        case .tight, .unbridgeableGap: tone = .watch
        case .notSupported: tone = .bad
        }
        label = card.stateLabel
        headline = card.headline
        if summary.state != .notSupported {
            leftAtEndLabel = "Left at \(summary.endAge)"
            leftAtEndValue = PlanStateCalculator.compactMoney(summary.leftAtEnd)
        } else {
            leftAtEndLabel = nil
            leftAtEndValue = nil
        }
    }
}

// MARK: - Home row: this week

/// "This week": what's left of the weekly target for day-to-day spending, and a quick way to log.
struct WeekSpendingRow: View {
    let week: WeekSummary
    let onOpen: () -> Void

    private var code: String { AppCurrency.code }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("This week").ottyEyebrow()
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("Log")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(OttyTheme.primary, in: Capsule())
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(OttyMoney.format(week.isOver ? week.overBy : week.left, code: code))
                        .font(OttyTheme.headline(28))
                        .foregroundStyle(week.isOver ? OttyTheme.warning : OttyTheme.textPrimary)
                    Text(week.isOver ? "over this week" : "left of \(OttyMoney.format(week.target, code: code))")
                        .font(.system(size: 15))
                        .foregroundStyle(OttyTheme.textSecondary)
                }

                WeekBar(week: week)

                Text(WeekWords.detail(week, code: code))
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .ottyCard()
    }
}

/// Spent so far, with a tick where an even pace would be by the end of today.
struct WeekBar: View {
    let week: WeekSummary
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let pace = week.target > 0 ? min(week.paceByToday / week.target, 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(OttyTheme.trackBackground)
                Capsule()
                    .fill(week.isOver ? OttyTheme.warning : OttyTheme.primary)
                    .frame(width: max(week.fractionSpent * w, week.spent > 0 ? height : 0))
                if !week.isOver && week.daysLeft > 1 {
                    Rectangle()
                        .fill(OttyTheme.textPrimary.opacity(0.35))
                        .frame(width: 2, height: height + 6)
                        .offset(x: pace * w - 1)
                }
            }
        }
        .frame(height: height)
    }
}

enum WeekWords {
    /// "€28 a day for 5 days" / "€40 over · new week starts Monday"
    static func detail(_ week: WeekSummary, code: String) -> String {
        if week.target <= 0 { return "Add your day-to-day spending in Me → Spending to get a weekly target." }
        if week.isOver {
            return "New week starts \(newWeekDay(week))"
        }
        if week.daysLeft == 1 { return "\(OttyMoney.format(week.left, code: code)) for today" }
        return "\(OttyMoney.format(week.perDayLeft, code: code)) a day for \(week.daysLeft) days"
    }

    static func newWeekDay(_ week: WeekSummary) -> String {
        week.weekEnd.formatted(.dateTime.weekday(.wide))
    }
}

// MARK: - Log spending sheet

struct LogSpendingSheet: View {
    @Bindable var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Double = 0
    @State private var justAdded: Double? = nil

    private static let quickAmounts = [5, 10, 20, 50]
    private var code: String { AppCurrency.code }
    private var monthly: Double { viewModel.profile.spending.variableMonthlySpending }
    private var week: WeekSummary { viewModel.spendLog.week(monthlyDayToDay: monthly) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 16) {
                        LiveCurrencyField(placeholder: "0", value: $amount)
                            .font(.system(size: 44, weight: .bold, design: .serif))
                            .fixedSize()
                            .frame(maxWidth: .infinity)

                        HStack(spacing: 8) {
                            ForEach(Self.quickAmounts, id: \.self) { quick in
                                Button {
                                    add(Double(quick))
                                } label: {
                                    Text(OttyMoney.plus(quick, code: code))
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(OttyTheme.primary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(OttyTheme.primary.opacity(0.1), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Button("Add") { add(amount) }
                            .buttonStyle(.ottyPrimary)
                            .disabled(amount <= 0)
                            .opacity(amount <= 0 ? 0.5 : 1)

                        if let justAdded {
                            Text("Added \(OttyMoney.format(justAdded, code: code)).")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(OttyTheme.primary)
                                .transition(.opacity)
                        }
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(OttyTheme.cardBackground)
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(week.isOver
                                 ? "\(OttyMoney.format(week.overBy, code: code)) over"
                                 : "\(OttyMoney.format(week.left, code: code)) left")
                                .font(OttyTheme.headline(22))
                                .foregroundStyle(week.isOver ? OttyTheme.warning : OttyTheme.textPrimary)
                            Spacer()
                            Text("\(OttyMoney.format(week.spent, code: code)) of \(OttyMoney.format(week.target, code: code))")
                                .font(.system(size: 14))
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        WeekBar(week: week)
                        Text(WeekWords.detail(week, code: code))
                            .font(.system(size: 13))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(OttyTheme.cardBackground)

                    ForEach(viewModel.spendLog.entries(in: week)) { entry in
                        HStack {
                            Text(entry.date.formatted(.dateTime.weekday(.wide).hour().minute()))
                                .font(.system(size: 15))
                                .foregroundStyle(OttyTheme.textSecondary)
                            Spacer()
                            Text(OttyMoney.format(entry.amount, code: code))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(OttyTheme.textPrimary)
                        }
                        .listRowBackground(OttyTheme.cardBackground)
                        .swipeActions {
                            Button(role: .destructive) {
                                viewModel.spendLog.delete(entry.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("This week")
                } footer: {
                    Text("Your weekly target is your day-to-day spending (\(OttyMoney.format(monthly, code: code)) a month) spread over the year. Fixed costs like rent aren't counted here. What you log fills in your monthly check-in. Add the Otty widget to your Home Screen to log with one tap.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(OttyBackgroundView())
            .navigationTitle("Log spending")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func add(_ value: Double) {
        guard value > 0 else { return }
        viewModel.spendLog.add(value)
        amount = 0
        withAnimation { justAdded = value }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
