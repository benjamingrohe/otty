import SwiftUI
import Charts

/// Lets someone explore how adjusting spending, Social Security claiming age,
/// or real estate sale timing would affect their plan — WITHOUT touching
/// their actual saved profile. Every adjustment builds a fresh temporary copy
/// of the real profile, re-runs the real engine, and compares the result
/// against the real baseline. Nothing here persists unless a future "Apply to
/// My Plan" action is added — v1 is exploration only.
struct WhatIfExplorerView: View {
    @Bindable var viewModel: ProfileViewModel

    @State private var spendingAdjustmentPercent: Double = 0
    @State private var ssClaimingAges: [UUID: SocialSecurityClaimingAge] = [:]
    @State private var homeSales: [UUID: HomeSale] = [:]
    /// nil = stop when the plan says (work income ends as entered).
    @State private var stopAge: Double? = nil
    @State private var whatIfResult: ProjectionResult

    /// What to try with a home. Only stored when it differs from the plan.
    private enum HomeSale: Equatable {
        case keep
        case sell(year: Int)
    }

    init(viewModel: ProfileViewModel) {
        self.viewModel = viewModel
        _whatIfResult = State(initialValue: viewModel.result)
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var socialSecuritySources: [IncomeSource] {
        // Spain's public pension has one ordinary age and no early or late amounts to compare.
        guard viewModel.profile.country == .unitedStates else { return [] }
        return viewModel.profile.incomeSources.filter {
            $0.incomeType == .socialSecurity && $0.socialSecurityFRAMonthlyBenefit != nil && claimingAges(for: $0).count > 1
        }
    }

    /// The ages still open to choose. Nobody can claim in the past, or undo a claim that has started.
    private func claimingAges(for source: IncomeSource) -> [SocialSecurityClaimingAge] {
        let people = viewModel.profile.household.people
        let age = (people.first { $0.id == source.ownerID } ?? people.first)?.currentAge ?? 0
        guard source.startAge > age else { return [] }
        return SocialSecurityClaimingAge.allCases.filter { $0.rawValue >= age }
    }

    private var realEstateAssets: [Asset] {
        viewModel.profile.assets.filter { $0.category == .realEstate }
    }

    private var hasChanges: Bool {
        spendingAdjustmentPercent != 0 || !ssClaimingAges.isEmpty || !homeSales.isEmpty || stopAge != nil
    }

    /// The first person's work income that stopping would end (what the stop-age lever moves).
    private var workIncome: [IncomeSource] {
        let firstID = viewModel.profile.household.people.first?.id
        return viewModel.planProfile.incomeSources.filter {
            $0.incomeType == .general && !$0.continuesAfterRetirement && ($0.ownerID == nil || $0.ownerID == firstID)
        }
    }

    private var plannedStopAge: Int {
        let range = viewModel.profile.household.retirementAgeRange
        let ends = workIncome.compactMap(\.endAge)
        return min(max(ends.max() ?? viewModel.profile.goal.statedTargetAge ?? 65, range.lowerBound), range.upperBound)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Adjust the levers below to see how your plan responds. This is just exploring — nothing here changes your actual saved plan.")
                    .font(.system(size: 14))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                comparisonChart
                    .frame(height: 220)
                    .ottyCard()

                legendRow

                outcomeSummary

                if !workIncome.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("When you stop working").ottyEyebrow()
                        stopAgeControl
                    }
                    .ottyCard()
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("Variable spending").ottyEyebrow()
                    spendingControl
                }
                .ottyCard()

                if !socialSecuritySources.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Social Security").ottyEyebrow()
                        ForEach(socialSecuritySources) { source in
                            ssClaimingAgeControl(for: source)
                        }
                    }
                    .ottyCard()
                }

                if !realEstateAssets.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Your home").ottyEyebrow()
                        ForEach(realEstateAssets) { asset in
                            realEstateSlider(for: asset)
                        }
                    }
                    .ottyCard()
                }

                if hasChanges {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            spendingAdjustmentPercent = 0
                            ssClaimingAges = [:]
                            homeSales = [:]
                            stopAge = nil
                        }
                        recompute()
                    } label: {
                        Text("Reset to my plan")
                    }
                    .buttonStyle(.ottySecondary)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding()
        }
        .ottyBackground()
        .navigationTitle("Quick try")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Chart

    private var maxPlanYear: Int {
        currentYear + viewModel.profile.household.totalPlanYears
    }

    private var maxChartBalance: Double {
        let baselineMax = viewModel.result.yearByYear.map(\.endingBalance).max() ?? 0
        let whatIfMax = whatIfResult.yearByYear.map(\.endingBalance).max() ?? 0
        return max(max(baselineMax, whatIfMax), 1)
    }

    /// Liquid assets + income, adjusted to reveal a running liquidity
    /// deficit — same approach as the main Trajectory chart. Once a real
    /// shortfall hits, this dips below zero and stays dipped (or worsens) as
    /// long as shortfalls continue, since a real negative balance carries
    /// forward rather than resetting each year. The real engine, plan
    /// status, and every what-if simulation are untouched — this only
    /// affects what this display line shows.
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

    private var whatIfLiquidSeries: [Int: Double] {
        adjustedLiquidSeries(for: whatIfResult.yearByYear)
    }

    private var currentLiquidSeries: [Int: Double] {
        adjustedLiquidSeries(for: viewModel.result.yearByYear)
    }

    /// A tight, PROPORTIONAL negative range based on how deep either
    /// scenario's adjusted liquid line actually goes.
    private var yDomainMin: Double {
        let whatIfMin = whatIfLiquidSeries.values.min() ?? 0
        let currentMin = currentLiquidSeries.values.min() ?? 0
        return min(min(whatIfMin, currentMin), 0) * 1.15
    }

    /// Splits a (yearIndex -> value) series into small 2-point segments, each
    /// independently colored — normal color if both endpoints are
    /// non-negative, red if both are negative. Segments where the line
    /// actually CROSSES zero are split at the precise interpolated crossing
    /// point (matching how Swift Charts draws a straight line between the
    /// two real data points), so the color change lines up exactly with the
    /// crossing rather than extending across the whole segment. Each piece
    /// gets a unique series identity so Swift Charts renders it as an
    /// independent line piece. Replaces an earlier attempt at shading the
    /// area below zero, which produced rendering artifacts — Swift Charts
    /// appears to struggle with multiple stacked AreaMarks in this
    /// configuration, while coloring thin line strokes is far more reliable.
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
                segments.append(LineSegment(
                    startYear: x1, startValue: value1,
                    endYear: x2, endValue: value2,
                    isNegative: value1 < 0
                ))
            } else {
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

    private var comparisonChart: some View {
        Chart {
            ForEach(whatIfResult.yearByYear) { year in
                LineMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance),
                    series: .value("Series", "What If")
                )
                .foregroundStyle(OttyTheme.chartWhatIf)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }
            ForEach(viewModel.result.yearByYear) { year in
                LineMark(
                    x: .value("Year", currentYear + year.yearIndex),
                    y: .value("Balance", year.endingBalance),
                    series: .value("Series", "Current")
                )
                .foregroundStyle(.black)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)
            }
            ForEach(coloredSegments(from: whatIfLiquidSeries)) { segment in
                LineMark(
                    x: .value("Year", segment.startYear),
                    y: .value("Liquid", segment.startValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(segment.isNegative ? OttyTheme.warning : OttyTheme.chartWhatIf)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [2, 2]))

                LineMark(
                    x: .value("Year", segment.endYear),
                    y: .value("Liquid", segment.endValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(segment.isNegative ? OttyTheme.warning : OttyTheme.chartWhatIf)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [2, 2]))
            }
            ForEach(coloredSegments(from: currentLiquidSeries)) { segment in
                LineMark(
                    x: .value("Year", segment.startYear),
                    y: .value("Liquid", segment.startValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(segment.isNegative ? OttyTheme.warning : Color.black)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [2, 2]))

                LineMark(
                    x: .value("Year", segment.endYear),
                    y: .value("Liquid", segment.endValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(segment.isNegative ? OttyTheme.warning : Color.black)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [2, 2]))
            }
            RuleMark(y: .value("Zero", 0))
                .foregroundStyle(OttyTheme.textSecondary.opacity(0.3))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        // Explicit domains — without these, Swift Charts auto-infers the axis
        // range from all plotted values, and if anything ever produces an
        // out-of-expected-range value, the WHOLE chart's scale distorts to
        // accommodate it (exactly what caused the earlier broken rendering).
        // Locking both axes to the known-correct range makes this robust
        // regardless of the underlying cause. The negative floor is tight and
        // proportional to how deep the adjusted liquid line actually goes —
        // 0 (no negative space at all) when neither scenario ever dips.
        .chartXScale(domain: currentYear...maxPlanYear)
        .chartYScale(domain: yDomainMin...(maxChartBalance * 1.1))
        .chartYAxis {
            // Default axis formatting switches to scientific notation (e.g.
            // "3.0E6") once values reach the millions — compact currency
            // notation ("$3.0M") is far more readable at a glance.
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
        .animation(.easeInOut(duration: 0.3), value: whatIfResult.endingBalance)
    }

    private var legendRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1).fill(Color.black).frame(width: 12, height: 2.5)
                    Text("Your plan").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1).fill(OttyTheme.chartWhatIf).frame(width: 12, height: 2.5)
                    Text("What if").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
            }
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    DashedSwatch(color: .black)
                    Text("Your plan, liquid + income").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
                HStack(spacing: 4) {
                    DashedSwatch(color: OttyTheme.chartWhatIf)
                    Text("What if, liquid + income").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
            }
        }
    }

    // MARK: - Outcome summary

    private var outcomeSummary: some View {
        PlanComparisonCard(
            planResult: viewModel.result,
            whatIfName: "What if",
            whatIfResult: whatIfResult,
            household: viewModel.profile.household,
            isChanged: hasChanges,
            statusMessage: statusMessage
        )
    }

    private var statusMessage: String? {
        guard hasChanges else { return nil }
        let baselineStatus = viewModel.result.status
        let whatIfStatus = whatIfResult.status
        if whatIfStatus == baselineStatus {
            return nil
        }
        return "This would change your plan status from \(statusLabel(baselineStatus)) to \(statusLabel(whatIfStatus))."
    }

    private func statusLabel(_ status: RunwayStatus) -> String {
        switch status {
        case .green: return "On Track"
        case .yellow: return "At Risk"
        case .warning: return "Temporary Gap"
        case .red: return "Off Track"
        }
    }

    // MARK: - Spending lever

    private var whatIfMonthlySpending: Double {
        max(viewModel.profile.spending.variableMonthlySpending * (1 + spendingAdjustmentPercent / 100), 0)
    }

    private var spendingControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(whatIfMonthlySpending, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                    .font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text("/mo")
                    .font(.subheadline)
                    .foregroundStyle(OttyTheme.textSecondary)
                Spacer()
                Text("\(spendingAdjustmentPercent >= 0 ? "+" : "")\(Int(spendingAdjustmentPercent))%")
                    .font(.caption.bold())
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            Slider(
                value: $spendingAdjustmentPercent,
                in: -50...50,
                step: 5,
                onEditingChanged: { editing in
                    if !editing { recompute() }
                }
            )
            .tint(OttyTheme.primary)
            Text("Your current baseline is \(viewModel.profile.spending.variableMonthlySpending, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))/mo.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    // MARK: - Stop-age lever

    private var stopAgeControl: some View {
        let range = viewModel.profile.household.retirementAgeRange
        let value = Int(stopAge ?? Double(plannedStopAge))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Stop at \(value)")
                    .font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                Spacer()
                if value != plannedStopAge {
                    Text(value > plannedStopAge ? "\(value - plannedStopAge) years later" : "\(plannedStopAge - value) years earlier")
                        .font(.caption.bold())
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
            Slider(
                value: Binding(get: { stopAge ?? Double(plannedStopAge) }, set: { stopAge = $0 }),
                in: Double(range.lowerBound)...Double(max(range.upperBound, range.lowerBound + 1)),
                step: 1,
                onEditingChanged: { editing in
                    if !editing { recompute() }
                }
            )
            .tint(OttyTheme.primary)
            Text("Your plan has your work income ending at \(plannedStopAge).")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    // MARK: - Social Security lever

    private func ssClaimingAgeControl(for source: IncomeSource) -> some View {
        let currentSelection = ssClaimingAges[source.id] ?? source.socialSecurityClaimingAge ?? .fullRetirementAge
        return VStack(alignment: .leading, spacing: 8) {
            Text(source.name)
                .font(.subheadline.bold())
                .foregroundStyle(OttyTheme.textPrimary)
            Picker("Claiming Age", selection: Binding(
                get: { currentSelection },
                set: { newValue in
                    ssClaimingAges[source.id] = newValue == source.socialSecurityClaimingAge ? nil : newValue
                    recompute()
                }
            )) {
                ForEach(claimingAges(for: source)) { age in
                    Text("At \(age.rawValue)").tag(age)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Real estate lever

    private func plannedSale(of asset: Asset) -> HomeSale {
        viewModel.planProfile.plannedSaleYear(of: asset.id).map { .sell(year: max($0, currentYear)) } ?? .keep
    }

    private func setSale(_ sale: HomeSale, for asset: Asset) {
        homeSales[asset.id] = sale == plannedSale(of: asset) ? nil : sale
    }

    private func realEstateSlider(for asset: Asset) -> some View {
        let sale = homeSales[asset.id] ?? plannedSale(of: asset)
        let years = currentYear...maxPlanYear
        let saleYear: Int? = if case .sell(let year) = sale { year } else { nil }
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { saleYear != nil },
                set: { isOn in
                    if isOn {
                        if case .sell(let year) = plannedSale(of: asset) {
                            setSale(.sell(year: year), for: asset)
                        } else {
                            setSale(.sell(year: min(currentYear + 10, years.upperBound)), for: asset)
                        }
                    } else {
                        setSale(.keep, for: asset)
                    }
                    recompute()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(asset.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text(saleYear.map { "Sell in \(String($0))" } ?? "Keep it")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
            .tint(OttyTheme.primary)

            if let saleYear {
                Slider(
                    value: Binding(
                        get: { Double(saleYear) },
                        set: { setSale(.sell(year: Int($0)), for: asset) }
                    ),
                    in: Double(years.lowerBound)...Double(max(years.upperBound, years.lowerBound + 1)),
                    step: 1,
                    onEditingChanged: { editing in
                        if !editing { recompute() }
                    }
                )
                .tint(OttyTheme.primary)
            }
        }
    }

    // MARK: - Recompute

    private func buildWhatIfProfile() -> FinancialProfile {
        var profile = viewModel.planProfile
        if let stopAge {
            profile = ProjectionEngine.profile(profile, retiringAt: Int(stopAge))
        }

        let multiplier = 1 + spendingAdjustmentPercent / 100
        profile.spending.variableMonthlySpending = max(viewModel.profile.spending.variableMonthlySpending * multiplier, 0)

        for index in profile.incomeSources.indices {
            if let age = ssClaimingAges[profile.incomeSources[index].id] {
                profile.incomeSources[index].claim(at: age)
            }
        }

        for (assetID, sale) in homeSales {
            switch sale {
            case .keep: profile.setSaleYear(nil, of: assetID)
            case .sell(let year): profile.setSaleYear(year, of: assetID)
            }
        }

        return profile
    }

    private func recompute() {
        withAnimation(.easeInOut(duration: 0.3)) {
            whatIfResult = ProjectionEngine.project(profile: buildWhatIfProfile())
        }
    }
}

private struct DashedSwatch: View {
    let color: Color

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 1.25))
            path.addLine(to: CGPoint(x: 12, y: 1.25))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 2.5]))
        .frame(width: 12, height: 2.5)
    }
}
