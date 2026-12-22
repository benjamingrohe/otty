import SwiftUI

/// The Plan tab: what the person expects to happen, year by year, read by age.
///
/// One row per year that has something in it (today, Social Security, work ending,
/// a 401(k) unlocking, a life event, the stop age, a cash gap, running out, the end
/// of the plan). Quiet years in between fold into one line. Events marked
/// "I expect this" are part of the plan (Home includes them); "just exploring"
/// events are drawn dashed and change nothing. A bar at the bottom always shows
/// the money left at the end of the plan.
struct PlanTimelineView: View {
    @Bindable var viewModel: ProfileViewModel

    @State private var isShowingTemplatePicker = false
    @State private var editingEvent: LifeEvent?
    @State private var editingAssetContext: AssetSheetContext?
    @State private var editingIncomeContext: IncomeSheetContext?
    @State private var showingPlanDetail = false
    @State private var showingBalance = false

    private typealias Calc = PlanStateCalculator
    static let amberInk = Color(red: 0.549, green: 0.353, blue: 0.118)      // #8C5A1E
    static let amberFill = Color(red: 0.984, green: 0.945, blue: 0.882)     // #FBF1E1

    private var currentYear: Int { Calendar.current.component(.year, from: Date()) }
    private var plan: PlanStateSummary? { viewModel.homeAnalysis?.planState }

    var body: some View {
        NavigationStack {
            ZStack {
                OttyBackgroundView()
                if let plan {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            PlanChangeBanner(viewModel: viewModel)
                                .padding(.bottom, 16)
                            intro(plan)
                                .padding(.bottom, 18)
                            ForEach(Array(sections(plan).enumerated()), id: \.element.year) { index, section in
                                if index > 0 {
                                    let previous = sections(plan)[index - 1].year
                                    if section.year - previous > 1 {
                                        QuietYearsRow(count: section.year - previous - 1)
                                    }
                                }
                                yearSection(section)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                    .safeAreaInset(edge: .bottom) {
                        LeftAtEndBar(plan: plan, balances: viewModel.result.yearByYear.map(\.endingBalance)) {
                            showingBalance = true
                        }
                    }
                } else {
                    ProgressView("Working out your plan…")
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isShowingTemplatePicker = true
                    } label: {
                        Label("Add a life event", systemImage: "plus")
                    }
                }
            }
            .navigationDestination(isPresented: $showingBalance) {
                TrajectoryDetailView(result: viewModel.result, currentYear: currentYear, profile: viewModel.planProfile, viewModel: viewModel)
            }
            .task(id: viewModel.profileFingerprint) {
                await viewModel.refreshHomeAnalysis()
            }
            .sheet(isPresented: $isShowingTemplatePicker) {
                LifeEventTemplatePickerView(viewModel: viewModel) { newEvent in
                    viewModel.profile.lifeEventsPlan.events.append(newEvent)
                    viewModel.save()
                }
            }
            .sheet(item: $editingEvent) { event in
                LifeEventCustomizeView(
                    template: event.templateType,
                    viewModel: viewModel,
                    existingEvent: event,
                    onSave: { updated in
                        if let index = viewModel.profile.lifeEventsPlan.events.firstIndex(where: { $0.id == updated.id }) {
                            viewModel.profile.lifeEventsPlan.events[index] = updated
                            viewModel.save()
                        }
                    },
                    onDelete: {
                        viewModel.profile.lifeEventsPlan.events.removeAll { $0.id == event.id }
                        viewModel.save()
                    }
                )
            }
            .sheet(item: $editingAssetContext) { context in
                AddAssetSheet(viewModel: viewModel, context: context)
            }
            .sheet(item: $editingIncomeContext) { context in
                AddIncomeSheet(viewModel: viewModel, context: context)
            }
            .sheet(isPresented: $showingPlanDetail) {
                if let plan {
                    PlanDetailSheet(summary: plan, viewModel: viewModel, onAdded: { showingPlanDetail = false })
                }
            }
        }
    }

    // MARK: - Intro

    private func intro(_ plan: PlanStateSummary) -> some View {
        let planned = viewModel.profile.lifeEventsPlan.events.filter(\.inPlan).count
        let exploring = viewModel.profile.lifeEventsPlan.events.count - planned
        var text = "What you expect to happen, by age."
        if planned > 0 {
            text += " \(planned) life event\(planned == 1 ? " is" : "s are") part of your plan."
        } else {
            text += " Add a life event to make it part of your plan."
        }
        if exploring > 0 {
            text += " Dashed ones are just exploring and don't change it."
        }
        return Text(text)
            .font(.system(size: 15))
            .foregroundStyle(OttyTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Rows

    struct YearSection {
        let year: Int
        var items: [Item]
    }

    struct Item: Identifiable {
        enum Kind {
            case today
            case fact(TimelineFact)
            case event(LifeEvent)
            case stop(isGoal: Bool)
            case gap(GapAnalysis)
            case runOut
            case end
        }
        let id = UUID()
        let kind: Kind
        let icon: String
        let title: String
        let detail: String?
        /// Sorting inside a year: what starts things first, what ends them last.
        let order: Int
    }

    private func sections(_ plan: PlanStateSummary) -> [YearSection] {
        let profile = viewModel.profile
        let endYear = plan.endYear
        var items: [(Int, Item)] = []

        let startBalance = viewModel.result.yearByYear.first?.startingBalance ?? 0
        items.append((currentYear, Item(kind: .today, icon: "📍", title: "Today",
                                        detail: "\(Calc.compactMoney(startBalance)) saved and invested", order: 0)))

        // From the plan, not as entered: work ends at the stop age, not at the job's own end age.
        for fact in existingTimelineFacts(profile: viewModel.planProfile, currentYear: currentYear)
        where fact.calendarYear > currentYear && fact.calendarYear <= endYear {
            items.append((fact.calendarYear, Item(kind: .fact(fact), icon: fact.icon, title: Self.plainFact(fact.label), detail: nil, order: 2)))
        }

        for event in profile.lifeEventsPlan.events where event.calendarYear <= endYear {
            let year = max(event.calendarYear, currentYear)
            items.append((year, Item(kind: .event(event), icon: event.icon, title: event.name, detail: describe(event), order: 3)))
        }

        if let stopAge = plan.stopAge, stopAge >= plan.currentAge {
            let year = currentYear + stopAge - plan.currentAge
            let isGoal: Bool
            if case .target = plan.framing { isGoal = true } else { isGoal = false }
            let title = isGoal ? "Stop working" : "Earliest you could stop"
            let detail: String
            if isGoal {
                detail = plan.state.isOnTrack ? "Your goal. Your money supports it." : "Your goal. Not supported yet."
            } else {
                detail = "If every year after keeps going as planned"
            }
            items.append((year, Item(kind: .stop(isGoal: isGoal), icon: "🎯", title: title, detail: detail, order: 1)))
        }

        if let gap = plan.gap {
            let years = gap.years
            let detail = "About \(Calc.compactMoney(gap.totalShort)) short in total. " +
                (gap.isBridgeable ? "Something you own can cover it." : "Nothing you own covers it in time.")
            items.append((gap.startYear, Item(kind: .gap(gap), icon: "⚠️",
                                              title: years == 1 ? "Cash runs short in \(gap.startYear)" : "Cash runs short \(gap.startYear)–\(gap.endYear)",
                                              detail: detail, order: 4)))
        }

        if let runOutYear = plan.runOutYear, runOutYear <= endYear {
            items.append((runOutYear, Item(kind: .runOut, icon: "⛔️", title: "Money runs out",
                                           detail: "Bills after this year can't be paid. See ways back.", order: 5)))
        }

        let endDetail = plan.state == .notSupported
            ? "Planned to age \(plan.endAge)"
            : "\(Calc.compactMoney(plan.leftAtEnd)) left" + (plan.isInheritanceGoal ? " (goal \(Calc.compactMoney(plan.goalAmount)))" : "")
        items.append((endYear, Item(kind: .end, icon: "🏁", title: "End of plan", detail: endDetail, order: 9)))

        let grouped = Dictionary(grouping: items, by: \.0)
        return grouped.keys.sorted().map { year in
            YearSection(year: year, items: grouped[year]!.map(\.1).sorted { $0.order < $1.order })
        }
    }

    /// "Ben's Salary ends" reads fine; the old 401(k) label was written for a different layout.
    private static func plainFact(_ label: String) -> String {
        label.replacingOccurrences(of: "401(k)/IRA penalty-free withdrawals", with: "401(k) and IRA open up without penalty")
    }

    private func describe(_ event: LifeEvent) -> String {
        var parts: [String] = []
        if event.inPlan, event.templateType == .sellRealEstate,
           let asset = viewModel.profile.assets.first(where: { $0.id == event.relatedAssetID }) {
            parts.append("Sells \(asset.name)")
        } else if event.oneTimeImpact != 0 {
            parts.append("\(event.oneTimeImpact > 0 ? "+" : "−")\(Calc.compactMoney(abs(event.oneTimeImpact))) once")
        }
        let monthly = event.monthlyIncomeChange - event.monthlyFixedCostChange - event.monthlyVariableSpendingChange
        if monthly != 0 {
            var text = "\(monthly > 0 ? "+" : "−")\(Calc.money(abs(monthly)))/mo"
            if let years = event.durationYears { text += " for \(years) year\(years == 1 ? "" : "s")" }
            parts.append(text)
        }
        if parts.isEmpty { parts.append("No money change yet") }
        return parts.joined(separator: " · ")
    }

    /// "Ben 52 · Sanu 58" for the year.
    private func ages(in year: Int) -> String {
        let offset = year - currentYear
        return viewModel.profile.household.people
            .map { "\($0.name) \($0.currentAge + offset)" }
            .joined(separator: " · ")
    }

    @ViewBuilder
    private func yearSection(_ section: YearSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ages(in: section.year))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text(String(section.year))
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
                Spacer(minLength: 0)
            }
            ForEach(section.items) { item in
                itemRow(item)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func itemRow(_ item: Item) -> some View {
        switch item.kind {
        case .today, .end:
            TimelineCard(item: item, style: .plain)
        case .fact(let fact):
            Button {
                if let assetID = fact.relatedAssetID,
                   let asset = viewModel.profile.assets.first(where: { $0.id == assetID }) {
                    editingAssetContext = .edit(asset)
                } else if let sourceID = fact.relatedIncomeSourceID,
                          let source = viewModel.profile.incomeSources.first(where: { $0.id == sourceID }) {
                    editingIncomeContext = .edit(source)
                }
            } label: {
                TimelineCard(item: item, style: .quiet)
            }
            .buttonStyle(.plain)
        case .event(let event):
            Button { editingEvent = event } label: {
                TimelineCard(item: item, style: event.inPlan ? .planned : .exploring)
            }
            .buttonStyle(.plain)
        case .stop(let isGoal):
            TimelineCard(item: item, style: isGoal ? .goal : .possibleStop)
        case .gap, .runOut:
            Button { showingPlanDetail = true } label: {
                TimelineCard(item: item, style: item.icon == "⛔️" ? .danger : .gap)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Pieces

private struct TimelineCard: View {
    enum Style { case plain, quiet, planned, exploring, goal, possibleStop, gap, danger }
    let item: PlanTimelineView.Item
    let style: Style

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(item.icon)
                .font(.system(size: 20))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(titleColor)
                    if let tag {
                        Text(tag)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(tagColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(tagColor.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }
                if let detail = item.detail {
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(detailColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if isTappable {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.6))
                    .padding(.top, 4)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
        .overlay(border)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    private var isTappable: Bool {
        switch style {
        case .plain, .goal, .possibleStop: return false
        case .quiet: if case .fact(let fact) = item.kind { return fact.relatedAssetID != nil || fact.relatedIncomeSourceID != nil }; return false
        default: return true
        }
    }

    private var tag: String? {
        switch style {
        case .planned: return "In your plan"
        case .exploring: return "Just exploring"
        case .possibleStop: return "Possible"
        default: return nil
        }
    }

    private var tagColor: Color {
        style == .exploring ? OttyTheme.textSecondary : OttyTheme.primary
    }

    private var titleColor: Color {
        switch style {
        case .gap: return PlanTimelineView.amberInk
        case .danger: return OttyTheme.warning
        case .goal: return .white
        default: return OttyTheme.textPrimary
        }
    }

    private var detailColor: Color {
        switch style {
        case .gap: return PlanTimelineView.amberInk
        case .goal: return .white.opacity(0.85)
        default: return OttyTheme.textSecondary
        }
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .gap: PlanTimelineView.amberFill
        case .danger: OttyTheme.warning.opacity(0.10)
        case .goal: OttyTheme.primary
        case .exploring, .possibleStop: Color.clear
        case .quiet: OttyTheme.cardBackground.opacity(0.6)
        default: OttyTheme.cardBackground
        }
    }

    @ViewBuilder
    private var border: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        switch style {
        case .exploring:
            shape.strokeBorder(OttyTheme.textSecondary.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
        case .possibleStop:
            shape.strokeBorder(OttyTheme.primary.opacity(0.7), style: StrokeStyle(lineWidth: 1.4, dash: [5, 4]))
        case .planned:
            HStack(spacing: 0) {
                Rectangle().fill(OttyTheme.primary).frame(width: 4)
                Spacer(minLength: 0)
            }
        default:
            EmptyView()
        }
    }
}

private struct QuietYearsRow: View {
    let count: Int
    var body: some View {
        HStack(spacing: 8) {
            Text("⋮")
                .font(.system(size: 17, weight: .bold))
                .frame(width: 28)
            Text("\(count) quiet year\(count == 1 ? "" : "s")")
                .font(.system(size: 13))
        }
        .foregroundStyle(OttyTheme.textSecondary)
        .padding(.leading, 14)
        .padding(.vertical, 2)
    }
}

/// Always visible at the bottom of the Plan tab: the money left at the end, with a sparkline of the
/// balance. Tapping it opens Balance over time.
private struct LeftAtEndBar: View {
    let plan: PlanStateSummary
    let balances: [Double]
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.state == .notSupported ? "Money runs out" : "Money left at \(plan.endAge)")
                        .font(.system(size: 13))
                        .foregroundStyle(OttyTheme.textSecondary)
                    Text(plan.state == .notSupported
                         ? "at \(plan.runOutAge.map(String.init) ?? "—")"
                         : PlanStateCalculator.compactMoney(plan.leftAtEnd))
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(plan.state == .notSupported ? OttyTheme.warning : OttyTheme.textPrimary)
                }
                Spacer(minLength: 8)
                Sparkline(values: balances)
                    .stroke(plan.state == .notSupported ? OttyTheme.warning : OttyTheme.primary,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 110, height: 34)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Balance over time")
    }
}

private struct Sparkline: Shape {
    let values: [Double]
    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let low = min(values.min() ?? 0, 0)
        let high = max(values.max() ?? 1, low + 1)
        for (index, value) in values.enumerated() {
            let x = rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1)
            let y = rect.maxY - rect.height * CGFloat((value - low) / (high - low))
            if index == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}
