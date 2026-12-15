import SwiftUI
import Charts

/// A single saved scenario's own view — reached either right after finishing
/// the creation wizard, or by tapping a saved scenario card from Insights.
/// Shows this scenario vs. the real plan, what it actually changes, and
/// lets you edit or delete it.
struct ScenarioDetailView: View {
    @Bindable var viewModel: ProfileViewModel
    let scenario: LifeScenario
    @Environment(\.dismiss) private var dismiss

    @State private var showingEditor = false
    @State private var showingDeleteConfirmation = false
    // Computed once on init rather than as a computed property — this runs
    // the full segmented projection, and re-deriving it on every single
    // access (as a computed property would) gets expensive fast once the
    // chart's drag gesture is firing frequent view updates.
    @State private var scenarioResult: ScenarioRunner.Result
    @State private var selectedYearIndex: Int? = nil

    init(viewModel: ProfileViewModel, scenario: LifeScenario) {
        self.viewModel = viewModel
        self.scenario = scenario
        _scenarioResult = State(initialValue: ScenarioRunner.run(profile: viewModel.profile, scenario: scenario))
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var maxPlanYear: Int {
        currentYear + viewModel.profile.household.totalPlanYears
    }

    private var goalLineValue: Double {
        switch viewModel.profile.goal.goalType {
        case .zeroAtDeath: return 0
        case .leaveInheritance: return viewModel.profile.goal.inheritanceAmount
        }
    }

    // MARK: - Deficit-adjusted series
    //
    // Matches the main Insights chart's own "Liquid + Income" concept — the
    // raw ending balance can't fall below the floor the model enforces, so
    // once a plan actually runs out of money it just flatlines rather than
    // showing how far underwater it truly is. This tracks the same
    // cumulative-shortfall math to show the real picture, and drives both
    // the chart's dashed line and the ending-balance comparison below it.

    private func adjustedLiquidSeries(for yearByYear: [YearProjection]) -> [Int: Double] {
        var cumulativeShortfall: Double = 0
        var result: [Int: Double] = [:]
        for year in yearByYear.sorted(by: { $0.yearIndex < $1.yearIndex }) {
            cumulativeShortfall += year.unmetShortfall
            let liquidAssets = year.assetSnapshots
                .filter { $0.isAvailable }
                .reduce(0.0) { $0 + $1.equity }
            result[year.yearIndex] = liquidAssets + year.totalIncome - cumulativeShortfall
        }
        return result
    }

    private func adjustedFinalValue(for yearByYear: [YearProjection]) -> Double {
        let series = adjustedLiquidSeries(for: yearByYear)
        let maxIndex = yearByYear.map(\.yearIndex).max() ?? 0
        return series[maxIndex] ?? 0
    }

    private var balanceDelta: Double {
        adjustedFinalValue(for: scenarioResult.yearByYear) - adjustedFinalValue(for: viewModel.result.yearByYear)
    }

    private struct LineSegment: Identifiable {
        let id = UUID()
        let startYear: Double
        let startValue: Double
        let endYear: Double
        let endValue: Double
        let isNegative: Bool
    }

    /// Splits a (yearIndex -> value) series into small 2-point segments, each
    /// independently colored, with sign changes split at the precise
    /// interpolated zero-crossing — the exact same approach as the main
    /// Insights chart, copied rather than reinvented so both stay visually
    /// consistent.
    private func coloredSegments(from series: [Int: Double]) -> [LineSegment] {
        let sorted = series.sorted { $0.key < $1.key }
        guard sorted.count >= 2 else { return [] }
        var segments: [LineSegment] = []
        for i in 0..<(sorted.count - 1) {
            let (yearIndex1, value1) = sorted[i]
            let (yearIndex2, value2) = sorted[i + 1]
            let x1 = Double(currentYear + yearIndex1)
            let x2 = Double(currentYear + yearIndex2)

            if (value1 < 0) == (value2 < 0) {
                segments.append(LineSegment(startYear: x1, startValue: value1, endYear: x2, endValue: value2, isNegative: value1 < 0))
            } else {
                let fraction = (0 - value1) / (value2 - value1)
                let crossingX = x1 + (x2 - x1) * fraction
                segments.append(LineSegment(startYear: x1, startValue: value1, endYear: crossingX, endValue: 0, isNegative: value1 < 0))
                segments.append(LineSegment(startYear: crossingX, startValue: 0, endYear: x2, endValue: value2, isNegative: value2 < 0))
            }
        }
        return segments
    }

    private var chartYDomain: ClosedRange<Double> {
        var allValues = viewModel.result.yearByYear.map(\.endingBalance) + scenarioResult.yearByYear.map(\.endingBalance)
        allValues.append(goalLineValue)
        let baseLiquidMin = adjustedLiquidSeries(for: viewModel.result.yearByYear).values.min() ?? 0
        let scenarioLiquidMin = adjustedLiquidSeries(for: scenarioResult.yearByYear).values.min() ?? 0
        let minVal = min(allValues.min() ?? 0, baseLiquidMin, scenarioLiquidMin, 0)
        let maxVal = max(allValues.max() ?? 1, minVal + 1)
        let padding = (maxVal - minVal) * 0.1
        return (minVal - padding)...(maxVal + padding)
    }

    private var timingLabel: String {
        if let end = scenario.endYear {
            return "\(scenario.startYear)–\(end)"
        }
        return "Starting \(scenario.startYear), permanently"
    }

    private var selectedBaseYear: YearProjection? {
        guard let idx = selectedYearIndex else { return nil }
        return viewModel.result.yearByYear.first(where: { $0.yearIndex == idx })
    }

    private var selectedScenarioYear: YearProjection? {
        guard let idx = selectedYearIndex else { return nil }
        return scenarioResult.yearByYear.first(where: { $0.yearIndex == idx })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(scenario.name)
                        .font(OttyTheme.headline(26))
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text(timingLabel)
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }

                chart
                    .frame(height: 240)
                    .ottyCard()

                legend

                outcomeSummary

                if !changesSummary.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("What this scenario changes").ottyEyebrow()
                        ForEach(changesSummary, id: \.self) { line in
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
                    .ottyCard()
                }

                #if DEBUG
                NavigationLink {
                    DebugProjectionView(
                        viewModel: viewModel,
                        overrideYearByYear: scenarioResult.yearByYear,
                        overrideTitle: "\(scenario.name) — Year-by-Year"
                    )
                } label: {
                    HStack {
                        Label("Year-by-year detail", systemImage: "chart.xyaxis.line")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(OttyTheme.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.primary.opacity(0.6))
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.4))
                )
                #endif

                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    Text("Delete scenario")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.ottySecondary)
            }
            .padding()
        }
        .ottyBackground()
        .navigationTitle(scenario.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Edit") {
                    showingEditor = true
                }
                .foregroundStyle(OttyTheme.primary)
            }
        }
        .sheet(isPresented: $showingEditor) {
            ScenarioWizardView(viewModel: viewModel, context: .edit(scenario)) { _ in
                showingEditor = false
            }
        }
        .alert("Delete this scenario?", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                viewModel.profile.savedLifeScenarios.removeAll { $0.id == scenario.id }
                viewModel.notifyDataChanged()
                viewModel.save()
                dismiss()
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    @ViewBuilder
    private var chart: some View {
        Chart {
            ForEach(viewModel.result.yearByYear) { year in
                LineMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance),
                    series: .value("Series", "Base")
                )
                .foregroundStyle(.black)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }
            ForEach(scenarioResult.yearByYear) { year in
                LineMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance),
                    series: .value("Series", "Scenario")
                )
                .foregroundStyle(OttyTheme.numberAccent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }

            // Deficit-adjusted "true" lines — the same concept as the main
            // Insights chart's dashed line, so a plan that actually runs dry
            // reads as running dry (dipping negative) rather than
            // flatlining at the floor.
            ForEach(coloredSegments(from: adjustedLiquidSeries(for: viewModel.result.yearByYear))) { segment in
                LineMark(x: .value("Year", segment.startYear), y: .value("Liquid", segment.startValue), series: .value("Segment", segment.id.uuidString))
                    .foregroundStyle(segment.isNegative ? OttyTheme.warning : Color.black.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [5, 3]))
                LineMark(x: .value("Year", segment.endYear), y: .value("Liquid", segment.endValue), series: .value("Segment", segment.id.uuidString))
                    .foregroundStyle(segment.isNegative ? OttyTheme.warning : Color.black.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [5, 3]))
            }
            ForEach(coloredSegments(from: adjustedLiquidSeries(for: scenarioResult.yearByYear))) { segment in
                LineMark(x: .value("Year", segment.startYear), y: .value("Liquid", segment.startValue), series: .value("Segment", segment.id.uuidString))
                    .foregroundStyle(segment.isNegative ? OttyTheme.warning : OttyTheme.numberAccent.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [5, 3]))
                LineMark(x: .value("Year", segment.endYear), y: .value("Liquid", segment.endValue), series: .value("Segment", segment.id.uuidString))
                    .foregroundStyle(segment.isNegative ? OttyTheme.warning : OttyTheme.numberAccent.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [5, 3]))
            }

            // Marks exactly where this scenario's changes actually begin (and
            // end, if temporary) — without this, it's not obvious from the
            // chart alone why the two lines are identical up to a point and
            // then diverge.
            RuleMark(x: .value("Starts", scenario.startYear))
                .foregroundStyle(OttyTheme.numberAccent.opacity(0.4))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .annotation(position: .top, alignment: .leading, spacing: 4) {
                    Text("Starts")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.numberAccent)
                }
            if let endYear = scenario.endYear {
                RuleMark(x: .value("Ends", endYear))
                    .foregroundStyle(OttyTheme.numberAccent.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .annotation(position: .top, alignment: .leading, spacing: 4) {
                        Text("Ends")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.numberAccent)
                    }
            }

            if goalLineValue != 0 {
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            RuleMark(y: .value("Goal", goalLineValue))
                .foregroundStyle(OttyTheme.primary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 3]))
                .annotation(position: .top, alignment: .trailing, spacing: 4) {
                    Text("Goal")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.primary)
                }

            if let selectedIndex = selectedYearIndex {
                RuleMark(x: .value("Year", currentYear + selectedIndex))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                if let base = selectedBaseYear {
                    PointMark(x: .value("Year", currentYear + selectedIndex), y: .value("Balance", base.endingBalance))
                        .foregroundStyle(.black)
                        .symbolSize(60)
                }
                if let sc = selectedScenarioYear {
                    PointMark(x: .value("Year", currentYear + selectedIndex), y: .value("Balance", sc.endingBalance))
                        .foregroundStyle(OttyTheme.numberAccent)
                        .symbolSize(60)
                }
            }
        }
        // Explicit domains for the same reason as the What-If chart — Swift
        // Charts' auto-inference can distort the whole scale if any single
        // value swings unexpectedly.
        .chartXScale(domain: currentYear...maxPlanYear)
        .chartYScale(domain: chartYDomain)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(amount, format: .currency(code: AppCurrency.code).notation(.compactName))
                    }
                }
            }
        }
        .chartXAxis {
            // Years as plain numbers ("2030", not "2,030").
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let year = value.as(Int.self) {
                        Text(String(year))
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                updateSelection(at: value.location, proxy: proxy, geo: geo)
                            }
                            .onEnded { _ in
                                withAnimation(.easeOut(duration: 0.15)) {
                                    selectedYearIndex = nil
                                }
                            }
                    )
            }
        }
        .overlay(alignment: .top) {
            if selectedYearIndex != nil {
                tooltip
                    .offset(y: -6)
                    .transition(.opacity)
            }
        }
        .animation(nil, value: selectedYearIndex)
    }

    private func updateSelection(at location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) {
        let plotFrame = geo[proxy.plotAreaFrame]
        let xPosition = location.x - plotFrame.origin.x
        guard let tappedYear = proxy.value(atX: xPosition, as: Int.self) else { return }
        let closest = viewModel.result.yearByYear.min { a, b in
            abs((currentYear + a.yearIndex) - tappedYear) < abs((currentYear + b.yearIndex) - tappedYear)
        }
        selectedYearIndex = closest?.yearIndex
    }

    @ViewBuilder
    private var tooltip: some View {
        if let idx = selectedYearIndex {
            let baseAdjusted = adjustedLiquidSeries(for: viewModel.result.yearByYear)[idx] ?? 0
            let scenarioAdjusted = adjustedLiquidSeries(for: scenarioResult.yearByYear)[idx] ?? 0
            VStack(spacing: 4) {
                Text("\(String(currentYear + idx))")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
                HStack(spacing: 10) {
                    VStack(spacing: 1) {
                        Text(selectedBaseYear?.endingBalance ?? 0, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                            .font(.system(size: 12, weight: .bold, design: .serif))
                            .foregroundStyle(.black)
                        Text(baseAdjusted, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                            .font(.caption)
                            .foregroundStyle(baseAdjusted < 0 ? OttyTheme.warning : OttyTheme.textSecondary)
                    }
                    Divider().frame(height: 24)
                    VStack(spacing: 1) {
                        Text(selectedScenarioYear?.endingBalance ?? 0, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                            .font(.system(size: 12, weight: .bold, design: .serif))
                            .foregroundStyle(OttyTheme.numberAccent)
                        Text(scenarioAdjusted, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                            .font(.caption)
                            .foregroundStyle(scenarioAdjusted < 0 ? OttyTheme.warning : OttyTheme.numberAccent)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(OttyTheme.cardBackground)
            .overlay(Capsule().stroke(OttyTheme.primary.opacity(0.3), lineWidth: 1))
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1).fill(Color.black).frame(width: 12, height: 2.5)
                Text("Your plan").font(.caption).foregroundStyle(OttyTheme.textSecondary)
            }
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1).fill(OttyTheme.numberAccent).frame(width: 12, height: 2.5)
                Text(scenario.name).font(.caption).foregroundStyle(OttyTheme.textSecondary)
            }
        }
    }

    private var finalYear: Int {
        currentYear + (viewModel.result.yearByYear.map(\.yearIndex).max() ?? viewModel.profile.household.totalPlanYears)
    }

    private var outcomeSummary: some View {
        let baseAdjusted = adjustedFinalValue(for: viewModel.result.yearByYear)
        let scenarioAdjusted = adjustedFinalValue(for: scenarioResult.yearByYear)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Ending balance in \(finalYear.formatted(.number.grouping(.never)))").ottyEyebrow()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your plan").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                    Text(baseAdjusted, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(baseAdjusted < 0 ? OttyTheme.warning : OttyTheme.textPrimary)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(scenario.name).font(.caption).foregroundStyle(OttyTheme.textSecondary)
                    Text(scenarioAdjusted, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(scenarioAdjusted < 0 ? OttyTheme.warning : OttyTheme.numberAccent)
                }
            }
            if abs(balanceDelta) > 1 {
                HStack(spacing: 4) {
                    Image(systemName: balanceDelta >= 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                    Text("\(balanceDelta >= 0 ? "+" : "-")\(abs(balanceDelta), format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) vs. your current plan")
                }
                .font(.caption.bold())
                .foregroundStyle(balanceDelta >= 0 ? OttyTheme.primary : OttyTheme.warning)
            }
            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private var statusMessage: String? {
        let baselineStatus = viewModel.result.status
        let scenarioStatus = scenarioResult.projectionResult.status
        if scenarioStatus == baselineStatus { return nil }
        return "This would change your plan status from \(statusLabel(baselineStatus)) to \(statusLabel(scenarioStatus))."
    }

    private func statusLabel(_ status: RunwayStatus) -> String {
        switch status {
        case .green: return "On Track"
        case .yellow: return "At Risk"
        case .warning: return "Temporary Gap"
        case .red: return "Off Track"
        }
    }

    private var changesSummary: [String] {
        var lines: [String] = []
        for id in scenario.removedIncomeSourceIDs {
            if let source = viewModel.profile.incomeSources.first(where: { $0.id == id }) {
                lines.append("Remove income: \(source.name)")
            }
        }
        for (id, amount) in scenario.incomeSourceOverrides {
            if let source = viewModel.profile.incomeSources.first(where: { $0.id == id }) {
                lines.append("\(source.name) becomes \(amount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/yr")
            }
        }
        for source in scenario.newIncomeSources {
            lines.append("New income: \(source.label) (\(source.annualAmount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/yr)")
        }
        if let spending = scenario.newMonthlyVariableSpending {
            lines.append("Variable spending becomes \(spending.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/mo")
        }
        for id in scenario.removedFixedExpenseIDs {
            if let expense = viewModel.profile.spending.fixedExpenses.first(where: { $0.id == id }) {
                lines.append("Remove expense: \(expense.name)")
            }
        }
        for (id, amount) in scenario.fixedExpenseOverrides {
            if let expense = viewModel.profile.spending.fixedExpenses.first(where: { $0.id == id }) {
                lines.append("\(expense.name) becomes \(amount.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0))))/mo")
            }
        }
        return lines
    }
}
