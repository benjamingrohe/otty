import SwiftUI
import Charts

/// Renders the projected balance over time as a line chart, colored to match the
/// plan's overall status. A temporary shortfall that later recovers (the "warning"
/// state) shows up naturally as the line dipping toward zero and rising again — no
/// extra annotation needed, the shape tells the story.
struct TrajectoryChartView: View {
    let yearByYear: [YearProjection]
    let currentYear: Int
    let status: RunwayStatus
    let goal: RetirementGoal
    var compact: Bool = true
    /// When this flips to true, the line animates drawing itself in from left
    /// to right instead of just appearing — used right after a check-in to
    /// reinforce that something just happened. Defaults to false so normal
    /// viewing (reopening the app, visiting Insights) just shows the full
    /// line immediately, no unwanted delay.
    var triggerReveal: Bool = false

    @State private var selectedYearIndex: Int? = nil
    @State private var revealProgress: Double = 1.0

    private var lineColor: Color {
        switch status {
        case .green: return OttyTheme.chartHealthy
        case .yellow: return .yellow
        case .warning: return .orange
        case .red: return OttyTheme.warning
        }
    }

    private var selectedProjection: YearProjection? {
        guard let selectedYearIndex else { return nil }
        return yearByYear.first { $0.yearIndex == selectedYearIndex }
    }

    /// Explicitly constrains the x-axis to the actual data range. Without this,
    /// Swift Charts defaults a plain numeric axis to include a zero baseline (like
    /// a bar chart would) — which, for calendar years like 2026-2064, compresses
    /// all the real data into a tiny sliver near the right edge of a [0, 2064]
    /// domain instead of filling the chart.
    private var xDomain: ClosedRange<Int> {
        let maxYearIndex = yearByYear.map(\.yearIndex).max() ?? 1
        let minYear = currentYear
        let maxYear = currentYear + maxYearIndex
        return minYear...max(maxYear, minYear + 1)
    }

    /// The "draw-in" effect: Swift Charts has no built-in line-trim animation,
    /// so this fakes it by animating how much of the X domain is currently
    /// visible — only data within the revealed range gets plotted, so the
    /// line appears to grow from left to right as revealProgress increases.
    private var revealedXDomain: ClosedRange<Int> {
        let full = xDomain
        guard revealProgress < 1.0 else { return full }
        let span = Double(full.upperBound - full.lowerBound)
        let revealedUpper = full.lowerBound + Int(span * revealProgress)
        return full.lowerBound...max(revealedUpper, full.lowerBound + 1)
    }

    /// Liquid (currently spendable) assets plus that year's income, adjusted
    /// to reveal a running liquidity deficit — NOT just a display trick, this
    /// mirrors what would actually happen if checking/savings had no floor:
    /// once a real shortfall hits, this line dips below zero and STAYS
    /// dipped (or worsens) as long as shortfalls continue, since a real
    /// negative balance carries forward and compounds rather than resetting
    /// each year. A later surplus year stops the gap from growing further,
    /// but doesn't erase what came before — a simplification, not a literal
    /// balance simulation, but the same underlying reality this app already
    /// tracks via unmetShortfall, just carried forward instead of discarded.
    /// The real engine, plan status, and every what-if simulation are
    /// completely untouched — this only affects what this ONE display line
    /// shows.
    private var adjustedLiquidSeries: [Int: Double] {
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

    /// A tight, PROPORTIONAL negative range based on how deep the adjusted
    /// liquid line actually goes — not an arbitrary "nice round" mirror of
    /// the positive scale. Zero anywhere in the plan going negative means
    /// zero negative space at all.
    private var goalLineValue: Double {
        switch goal.goalType {
        case .zeroAtDeath: return 0
        case .leaveInheritance: return goal.inheritanceAmount
        }
    }

    private var yDomain: ClosedRange<Double> {
        let maxBalance = yearByYear.map(\.endingBalance).max() ?? 0
        let domainMax = max(max(maxBalance, goalLineValue), 1) * 1.05
        let minLiquid = adjustedLiquidSeries.values.min() ?? 0
        let domainMin = min(minLiquid, 0) * 1.15
        return domainMin...domainMax
    }

    /// Splits a (yearIndex -> value) series into small 2-point segments, each
    /// independently colored — gray if both endpoints are non-negative, red
    /// if both are negative. Segments where the line actually CROSSES zero
    /// are split at the precise interpolated crossing point (matching how
    /// Swift Charts draws a straight line between the two real data points),
    /// so the color change lines up exactly with the crossing rather than
    /// extending across the whole segment. Each piece gets its own unique
    /// series identity so Swift Charts renders it as an independent line
    /// piece rather than trying to connect segments together or blend their
    /// colors. This replaces an earlier attempt at shading the area below
    /// zero, which caused rendering artifacts (Swift Charts appears to
    /// struggle with multiple stacked AreaMarks in this configuration) —
    /// coloring thin line strokes is far more reliable than layering
    /// semi-transparent fills.
    private struct LineSegment: Identifiable {
        let id = UUID()
        let startYear: Double
        let startValue: Double
        let endYear: Double
        let endValue: Double
        let isNegative: Bool
    }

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
                // Same sign throughout — no crossing, one plain segment.
                segments.append(LineSegment(
                    startYear: x1, startValue: value1,
                    endYear: x2, endValue: value2,
                    isNegative: value1 < 0
                ))
            } else {
                // Sign change — find exactly where the straight line between
                // these two points crosses zero, and split there.
                let fraction = (0 - value1) / (value2 - value1)
                let crossingX = x1 + (x2 - x1) * fraction
                segments.append(LineSegment(
                    startYear: x1, startValue: value1,
                    endYear: crossingX, endValue: 0,
                    isNegative: value1 < 0
                ))
                segments.append(LineSegment(
                    startYear: crossingX, startValue: 0,
                    endYear: x2, endValue: value2,
                    isNegative: value2 < 0
                ))
            }
        }
        return segments
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
        Chart {
            ForEach(yearByYear) { year in
                AreaMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance)
                )
                .foregroundStyle(lineColor.opacity(0.12))
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance),
                    series: .value("Series", "Total")
                )
                .foregroundStyle(lineColor)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }

            ForEach(coloredSegments(from: adjustedLiquidSeries)) { segment in
                LineMark(
                    x: .value("Year", segment.startYear),
                    y: .value("Liquid", segment.startValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(segment.isNegative ? OttyTheme.warning : OttyTheme.textSecondary)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [5, 3]))

                LineMark(
                    x: .value("Year", segment.endYear),
                    y: .value("Liquid", segment.endValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(segment.isNegative ? OttyTheme.warning : OttyTheme.textSecondary)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [5, 3]))
            }

            if goalLineValue != 0 {
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            if compact {
                RuleMark(y: .value("Goal", goalLineValue))
                    .foregroundStyle(OttyTheme.primary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 3]))
            } else {
                RuleMark(y: .value("Goal", goalLineValue))
                    .foregroundStyle(OttyTheme.primary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 3]))
                    .annotation(position: .top, alignment: .trailing, spacing: 4) {
                        Text("Goal")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.primary)
                    }
            }

            if let selected = selectedProjection {
                RuleMark(x: .value("Year", currentYear + selected.yearIndex))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1))

                PointMark(
                    x: .value("Year", currentYear + selected.yearIndex),
                    y: .value("Balance", selected.endingBalance)
                )
                .foregroundStyle(lineColor)
                .symbolSize(70)
            }
        }
        .chartXScale(domain: revealedXDomain)
        .chartYScale(domain: yDomain)
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: compact ? 3 : 5)) { value in
                AxisGridLine().foregroundStyle(OttyTheme.textSecondary.opacity(0.12))
                AxisValueLabel {
                    if let balance = value.as(Double.self) {
                        Text(balance, format: .currency(code: "USD").notation(.compactName))
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: compact ? 3 : 6)) { value in
                AxisGridLine().foregroundStyle(.clear)
                AxisValueLabel {
                    if let year = value.as(Int.self) {
                        Text(String(year))
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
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
            if let selected = selectedProjection {
                tooltip(for: selected)
                    .offset(y: -6)
                    .transition(.opacity)
            }
        }
        .frame(height: compact ? 150 : 260)
        .animation(nil, value: selectedYearIndex)
        legend
        }
        .onAppear {
            // Covers onboarding: this chart is freshly created with
            // triggerReveal already true, not transitioning to it — onChange
            // alone never witnesses that as a change.
            triggerRevealIfNeeded()
        }
        .onChange(of: triggerReveal) { _, _ in
            // Covers check-in: the chart already existed, so it genuinely
            // witnesses the value changing.
            triggerRevealIfNeeded()
        }
    }

    private func triggerRevealIfNeeded() {
        guard triggerReveal, revealProgress == 1.0 else { return }
        // Delayed on purpose: this fires at the same instant as the tab
        // switch and scroll-to-top, both of which are still visually
        // settling. Without a delay, the 1.3s draw-in animation can start
        // and finish entirely off-screen or mid-transition, before the
        // chart is actually something the eye can watch — the animation
        // itself was working, just invisible by the time attention arrived.
        revealProgress = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.easeOut(duration: 1.3)) {
                revealProgress = 1.0
            }
        }
    }

    private func updateSelection(at location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) {
        let plotFrame = geo[proxy.plotAreaFrame]
        let xPosition = location.x - plotFrame.origin.x
        guard let tappedYear = proxy.value(atX: xPosition, as: Int.self) else { return }
        let closest = yearByYear.min { a, b in
            abs((currentYear + a.yearIndex) - tappedYear) < abs((currentYear + b.yearIndex) - tappedYear)
        }
        selectedYearIndex = closest?.yearIndex
    }

    private func tooltip(for year: YearProjection) -> some View {
        let adjustedLiquid = adjustedLiquidSeries[year.yearIndex] ?? 0
        return VStack(spacing: 2) {
            Text("\(String(currentYear + year.yearIndex))")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
            Text(year.endingBalance, format: .currency(code: "USD").precision(.fractionLength(0)))
                .font(.system(size: 13, weight: .bold, design: .serif))
                .foregroundStyle(OttyTheme.textPrimary)
            HStack(spacing: 3) {
                Circle()
                    .fill(adjustedLiquid < 0 ? OttyTheme.warning : OttyTheme.textSecondary)
                    .frame(width: 5, height: 5)
                Text(adjustedLiquid, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.caption)
                    .foregroundStyle(adjustedLiquid < 0 ? OttyTheme.warning : OttyTheme.textSecondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(OttyTheme.cardBackground)
        .overlay(Capsule().stroke(OttyTheme.primary.opacity(0.3), lineWidth: 1))
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(lineColor)
                    .frame(width: 12, height: 2.5)
                Text("Total balance")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            HStack(spacing: 4) {
                DashedLineSwatch(color: OttyTheme.textSecondary)
                    .frame(width: 12, height: 2.5)
                Text("Liquid assets + income")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }
        }
    }
}

/// A tiny dashed-line swatch for the legend, matching the chart's actual dash
/// pattern rather than approximating it with a plain dotted SF Symbol.
private struct DashedLineSwatch: View {
    let color: Color

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 1.25))
            path.addLine(to: CGPoint(x: 12, y: 1.25))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [3, 2.5]))
    }
}

/// The compact card shown on Home, with a link through to the full-detail screen.
struct TrajectoryCard: View {
    let result: ProjectionResult
    let currentYear: Int
    let profile: FinancialProfile
    let viewModel: ProfileViewModel

    var body: some View {
        Button {
            viewModel.pendingTabSelection = 1
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Projected balance").ottyEyebrow()
                    Spacer()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                TrajectoryChartView(
                    yearByYear: result.yearByYear,
                    currentYear: currentYear,
                    status: result.status,
                    goal: profile.goal,
                    compact: true,
                    triggerReveal: viewModel.shouldAnimateHomeReveal
                )
            }
        }
        .buttonStyle(.plain)
        .ottyCard()
    }
}

// MARK: - Category colors (shared with the debug view's conventions)

extension AssetCategory {
    var trajectoryColor: Color {
        switch self {
        case .savings: return Color(red: 0.541, green: 0.639, blue: 0.467)       // #8AA377 sage green
        case .checking: return Color(red: 0.431, green: 0.561, blue: 0.639)      // #6E8FA3 dusty blue
        case .retirement401k: return Color(red: 0.545, green: 0.365, blue: 0.478) // #8B5D7A dusty plum
        case .stocks: return Color(red: 0.482, green: 0.486, blue: 0.659)        // #7B7CA8 muted periwinkle
        case .realEstate: return Color(red: 0.588, green: 0.443, blue: 0.290)    // #96714A warm clay brown
        case .other: return Color(red: 0.612, green: 0.569, blue: 0.525)         // #9C9186 warm taupe
        }
    }
}

// MARK: - Stacked-by-category chart data

private struct CategoryYearPoint: Identifiable {
    var id: String { "\(year)-\(category.rawValue)" }
    let year: Int
    let category: AssetCategory
    let equity: Double
}

/// Stacked area chart showing how each asset category contributes to total net
/// worth over time — the top of the stack is the total balance, same as the line
/// chart, but the composition is now visible too (e.g. watch a 401(k) band hold
/// flat while locked, or real estate equity grow as a mortgage pays down).
struct AssetStackedChartView: View {
    let yearByYear: [YearProjection]
    let currentYear: Int
    let status: RunwayStatus
    @Binding var selectedYearIndex: Int?

    private var totalLineColor: Color {
        switch status {
        case .green: return OttyTheme.chartHealthy
        case .yellow: return .yellow
        case .warning: return .orange
        case .red: return OttyTheme.warning
        }
    }

    private var categoriesPresent: [AssetCategory] {
        var seen: Set<AssetCategory> = []
        var ordered: [AssetCategory] = []
        for year in yearByYear {
            for snapshot in year.assetSnapshots where !seen.contains(snapshot.category) {
                seen.insert(snapshot.category)
                ordered.append(snapshot.category)
            }
        }
        return ordered
    }

    /// Each category's own equity value per year — plotted independently, NOT
    /// stacked. A stacked chart makes every line's position depend on unrelated
    /// categories below it, which is confusing; an independent line always sits at
    /// its own real value, so it's readable on its own.
    private var dataPoints: [CategoryYearPoint] {
        yearByYear.flatMap { year -> [CategoryYearPoint] in
            let byCategory = Dictionary(grouping: year.assetSnapshots, by: \.category)
            return byCategory.map { category, snapshots in
                CategoryYearPoint(
                    year: currentYear + year.yearIndex,
                    category: category,
                    equity: snapshots.reduce(0) { $0 + $1.equity }
                )
            }
        }
    }

    private var xDomain: ClosedRange<Int> {
        let maxYearIndex = yearByYear.map(\.yearIndex).max() ?? 1
        return currentYear...max(currentYear + maxYearIndex, currentYear + 1)
    }

    var body: some View {
        Chart {
            // Total balance — the stable "ceiling" line, unaffected by how the
            // individual category lines below it move.
            ForEach(yearByYear) { year in
                LineMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance),
                    series: .value("Series", "Total")
                )
                .foregroundStyle(totalLineColor)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }

            // Each category as its own independent line.
            ForEach(dataPoints) { point in
                LineMark(
                    x: .value("Year", point.year),
                    y: .value("Equity", point.equity),
                    series: .value("Series", point.category.rawValue)
                )
                .foregroundStyle(point.category.trajectoryColor)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }

            if let selected = selectedYearIndex {
                RuleMark(x: .value("Year", currentYear + selected))
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartXScale(domain: xDomain)
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisGridLine().foregroundStyle(OttyTheme.textSecondary.opacity(0.12))
                AxisValueLabel {
                    if let balance = value.as(Double.self) {
                        Text(balance, format: .currency(code: "USD").notation(.compactName))
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { value in
                AxisGridLine().foregroundStyle(.clear)
                AxisValueLabel {
                    if let year = value.as(Int.self) {
                        Text(String(year))
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .animation(nil, value: selectedYearIndex)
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
                    )
            }
        }
        .frame(height: 260)
    }

    private func updateSelection(at location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) {
        let plotFrame = geo[proxy.plotAreaFrame]
        let xPosition = location.x - plotFrame.origin.x
        guard let tappedYear = proxy.value(atX: xPosition, as: Int.self) else { return }
        let closest = yearByYear.min { a, b in
            abs((currentYear + a.yearIndex) - tappedYear) < abs((currentYear + b.yearIndex) - tappedYear)
        }
        selectedYearIndex = closest?.yearIndex
    }
}

/// A legend row (color dot + category name) for the chart, since the built-in
/// Swift Charts legend doesn't match Otty's styling. Includes "Total" since that
/// line is now drawn distinctly (thicker, status-colored) alongside the categories.
struct CategoryLegend: View {
    let categories: [AssetCategory]
    let totalColor: Color

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 5) {
                Rectangle()
                    .fill(totalColor)
                    .frame(width: 12, height: 3)
                Text("Total")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            FlowLayoutHStack(categories: categories)
        }
    }
}

private struct FlowLayoutHStack: View {
    let categories: [AssetCategory]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(categories) { category in
                HStack(spacing: 5) {
                    Circle()
                        .fill(category.trajectoryColor)
                        .frame(width: 8, height: 8)
                    Text(category.rawValue)
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
        }
    }
}

/// Per-year breakdown of individual assets — appears below the stacked chart when
/// a year is selected, since a full grid of every asset × every year would be far
/// too unwieldy to scroll on mobile.
struct AssetYearBreakdownTable: View {
    let year: YearProjection
    let currentYear: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(String(currentYear + year.yearIndex)) breakdown").ottyEyebrow()

            ForEach(year.assetSnapshots) { snapshot in
                HStack {
                    Circle()
                        .fill(snapshot.category.trajectoryColor)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(snapshot.assetName)
                            .font(.subheadline)
                            .foregroundStyle(OttyTheme.textPrimary)
                        if !snapshot.isAvailable {
                            Text("Locked · \(snapshot.yearsLockedRemaining) yr remaining")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.warning)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(snapshot.equity, format: .currency(code: "USD").precision(.fractionLength(0)))
                            .font(.subheadline.bold())
                            .foregroundStyle(OttyTheme.textPrimary)
                        if snapshot.growth != 0 {
                            Text("\(snapshot.growth >= 0 ? "+" : "")\(snapshot.growth, format: .currency(code: "USD").precision(.fractionLength(0))) growth")
                                .font(.caption)
                                .foregroundStyle(snapshot.growth >= 0 ? OttyTheme.primary : OttyTheme.textSecondary)
                        }
                    }
                }
                if snapshot.id != year.assetSnapshots.last?.id {
                    Divider()
                }
            }

            Divider()
            HStack {
                Text("Total")
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
                Spacer()
                Text(year.endingBalance, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
            }
        }
        .ottyCard()
    }
}

/// Full-detail trajectory screen, reached by tapping the Home card.
struct TrajectoryDetailView: View {
    let result: ProjectionResult
    let currentYear: Int
    let profile: FinancialProfile
    let viewModel: ProfileViewModel

    @State private var selectedYearIndex: Int? = nil
    @State private var scenarioWizardContext: ScenarioEditorContext? = nil
    @State private var presentedScenario: LifeScenario? = nil

    private var categoriesPresent: [AssetCategory] {
        var seen: Set<AssetCategory> = []
        var ordered: [AssetCategory] = []
        for year in result.yearByYear {
            for snapshot in year.assetSnapshots where !seen.contains(snapshot.category) {
                seen.insert(snapshot.category)
                ordered.append(snapshot.category)
            }
        }
        return ordered
    }

    private var selectedProjection: YearProjection? {
        guard let selectedYearIndex else { return nil }
        return result.yearByYear.first { $0.yearIndex == selectedYearIndex }
    }

    private var totalLineColor: Color {
        switch result.status {
        case .green: return OttyTheme.chartHealthy
        case .yellow: return .yellow
        case .warning: return .orange
        case .red: return OttyTheme.warning
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Insights")
                    .font(OttyTheme.headline(28))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                AddressTheGapSection(
                    viewModel: viewModel,
                    summaryTip: PlanTipsEngine.summaryTip(profile: profile, result: result, currentYear: currentYear),
                    gapDetails: PlanTipsEngine.gapDetails(result: result, currentYear: currentYear),
                    detailedTips: PlanTipsEngine.detailedTips(profile: profile, result: result, currentYear: currentYear)
                )

                VStack(alignment: .leading, spacing: 12) {
                    Text("Detail balance").ottyEyebrow()
                    CategoryLegend(categories: categoriesPresent, totalColor: totalLineColor)
                    AssetStackedChartView(
                        yearByYear: result.yearByYear,
                        currentYear: currentYear,
                        status: result.status,
                        selectedYearIndex: $selectedYearIndex
                    )
                }
                .ottyCard()

                if let selected = selectedProjection {
                    AssetYearBreakdownTable(year: selected, currentYear: currentYear)
                        .transition(.opacity)
                }

                Text("The thick line is your total balance. Each thinner colored line tracks one category on its own — drag along the chart to see the breakdown for any year. A line that flattens out while others keep moving is a locked asset — a 401(k) before 60, or real estate before it's sold.")
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)

                AssetRunwayCard(result: result, currentYear: currentYear, profile: profile)

                #if DEBUG
                NavigationLink {
                    DebugProjectionView(viewModel: viewModel)
                } label: {
                    HStack {
                        Label("Full year-by-year detail", systemImage: "chart.xyaxis.line")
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

                lifeScenariosSection

                NavigationLink {
                    AffordabilityCheckView(viewModel: viewModel)
                } label: {
                    PremiumLaunchLabel(
                        title: "Can I afford this?",
                        subtitle: "Check before you decide",
                        systemImage: "questionmark.circle"
                    )
                }
            }
            .padding(24)
            .animation(.easeOut(duration: 0.15), value: selectedYearIndex)
        }
        .ottyBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $scenarioWizardContext) { context in
            ScenarioWizardView(viewModel: viewModel, context: context) { newScenario in
                scenarioWizardContext = nil
                presentedScenario = newScenario
            }
        }
        .navigationDestination(item: $presentedScenario) { scenario in
            ScenarioDetailView(viewModel: viewModel, scenario: scenario)
        }
    }

    // MARK: - Life scenarios section

    private func scenarioTimingLabel(_ scenario: LifeScenario) -> String {
        if let end = scenario.endYear {
            return "\(scenario.startYear)–\(end)"
        }
        return "Starting \(scenario.startYear)"
    }

    @ViewBuilder
    private var lifeScenariosSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Life scenarios").ottyEyebrow()
                .padding(.horizontal, 4)

            Text("Explore a life change — like moving somewhere new, or a career break — and see exactly how it affects your plan.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .padding(.horizontal, 4)
                .padding(.bottom, 2)

            if viewModel.profile.savedLifeScenarios.isEmpty {
                Button {
                    scenarioWizardContext = .add
                } label: {
                    PremiumLaunchLabel(
                        title: "Create a scenario",
                        subtitle: "Set it up in a few steps",
                        systemImage: "sparkles"
                    )
                }
            } else {
                ForEach(viewModel.profile.savedLifeScenarios) { scenario in
                    Button {
                        presentedScenario = scenario
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scenario.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(OttyTheme.textPrimary)
                                Text(scenarioTimingLabel(scenario))
                                    .font(.caption)
                                    .foregroundStyle(OttyTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .ottyCard()
                }

                Button {
                    scenarioWizardContext = .add
                } label: {
                    PremiumLaunchLabel(
                        title: "New scenario",
                        subtitle: "Set it up in a few steps",
                        systemImage: "sparkles"
                    )
                }
            }
        }
    }
}

// MARK: - Asset runway (when each asset is projected to run out)

private struct AssetRunoutInfo: Identifiable {
    let id: UUID
    let name: String
    let category: AssetCategory
    let statusLabel: String
    let isDepleted: Bool // true = actually runs out; false = sold, or never runs out
}

/// A static, non-interactive breakdown of when each asset is projected to run out —
/// savings/checking "run out" when they hit their liquidity floor (not $0), real
/// estate with a planned sale shows the sale date instead of a depletion estimate,
/// and everything else runs out at $0. Since the underlying engine models year by
/// year (not month by month), the month shown is an estimate — interpolated from
/// how fast the balance is declining within the year it crosses the threshold.
struct AssetRunwayCard: View {
    let result: ProjectionResult
    let currentYear: Int
    let profile: FinancialProfile

    private static let monthNames = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]

    private struct PersonMilestone: Identifiable {
        let id: UUID
        let name: String
        let access401kLabel: String
        let socialSecurityLabel: String
    }

    private var personMilestones: [PersonMilestone] {
        profile.household.people.map { person in
            let access401kLabel: String
            if person.currentAge >= 60 {
                access401kLabel = "401(k) available now"
            } else {
                let year = currentYear + (60 - person.currentAge)
                access401kLabel = "401(k) at 60 in \(year)"
            }

            let ssSource = profile.incomeSources.first { source in
                source.incomeType == .socialSecurity &&
                (source.ownerID == person.id || (source.ownerID == nil && profile.household.people.count == 1))
            }
            let socialSecurityLabel: String
            if let ssSource, let claimingAge = ssSource.socialSecurityClaimingAge {
                if person.currentAge >= claimingAge.rawValue {
                    socialSecurityLabel = "Social Security active"
                } else {
                    let year = currentYear + (claimingAge.rawValue - person.currentAge)
                    socialSecurityLabel = "Social Security at \(claimingAge.rawValue) in \(year)"
                }
            } else {
                socialSecurityLabel = "No Social Security set up"
            }

            return PersonMilestone(
                id: person.id,
                name: person.name,
                access401kLabel: access401kLabel,
                socialSecurityLabel: socialSecurityLabel
            )
        }
    }

    private var rows: [AssetRunoutInfo] {
        profile.assets.map { asset in
            // Real estate with a planned sale doesn't gradually deplete — it
            // converts to cash all at once at sale, so show that date instead.
            if asset.category == .realEstate, let saleYear = asset.plannedSaleYear {
                return AssetRunoutInfo(
                    id: asset.id,
                    name: asset.name,
                    category: asset.category,
                    statusLabel: "Sold in \(saleYear)",
                    isDepleted: false
                )
            }

            let threshold: Double
            switch asset.category {
            case .savings: threshold = profile.liquiditySettings.savingsFloor
            case .checking: threshold = profile.liquiditySettings.checkingFloor
            default: threshold = 0
            }

            if let estimate = Self.estimateRunOut(assetID: asset.id, threshold: threshold, yearByYear: result.yearByYear, currentYear: currentYear) {
                return AssetRunoutInfo(
                    id: asset.id,
                    name: asset.name,
                    category: asset.category,
                    statusLabel: "~\(estimate)",
                    isDepleted: true
                )
            } else {
                return AssetRunoutInfo(
                    id: asset.id,
                    name: asset.name,
                    category: asset.category,
                    statusLabel: "Never runs out",
                    isDepleted: false
                )
            }
        }
    }

    private static func estimateRunOut(assetID: UUID, threshold: Double, yearByYear: [YearProjection], currentYear: Int) -> String? {
        for year in yearByYear {
            guard let snapshot = year.assetSnapshots.first(where: { $0.assetID == assetID }) else { continue }
            let yearStart = snapshot.startingBalance
            let yearEnd = snapshot.equity

            guard yearEnd <= threshold else { continue }

            let calendarYear = currentYear + year.yearIndex
            guard yearStart > threshold else {
                // Already at/below the threshold at the start of this year.
                return "\(monthNames[0]) \(calendarYear)"
            }

            let totalDecline = yearStart - yearEnd
            guard totalDecline > 0 else {
                return "\(monthNames[0]) \(calendarYear)"
            }
            let fraction = (yearStart - threshold) / totalDecline
            let monthIndex = min(max(Int(fraction * 12), 0), 11)
            return "\(monthNames[monthIndex]) \(calendarYear)"
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Key dates").ottyEyebrow()
            ForEach(personMilestones) { milestone in
                VStack(alignment: .leading, spacing: 2) {
                    Text(milestone.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text(milestone.access401kLabel)
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                    Text(milestone.socialSecurityLabel)
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                if milestone.id != personMilestones.last?.id {
                    Divider()
                }
            }

            Divider()
                .padding(.vertical, 4)

            Text("Asset runway").ottyEyebrow()
            Text("When each asset is projected to run out — savings and checking count as \"out\" once they hit their safety floor, not $0.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)

            ForEach(rows) { row in
                HStack {
                    Circle()
                        .fill(row.category.trajectoryColor)
                        .frame(width: 8, height: 8)
                    Text(row.name)
                        .font(.subheadline)
                        .foregroundStyle(OttyTheme.textPrimary)
                    Spacer()
                    Text(row.statusLabel)
                        .font(.subheadline.bold())
                        .foregroundStyle(row.isDepleted ? OttyTheme.warning : OttyTheme.textSecondary)
                }
                if row.id != rows.last?.id {
                    Divider()
                }
            }
        }
        .ottyCard()
    }
}
