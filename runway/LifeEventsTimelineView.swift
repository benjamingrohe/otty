import SwiftUI
import UIKit

/// Which chart, if any, is drawn in the lane beside the timeline. An enum
/// (rather than a Bool) so a layer is one more case. Raw values double as
/// the picker's labels and the stored preference, so adding a case never
/// invalidates what was already saved.
enum TimelineChartLayer: String, CaseIterable, Identifiable {
    case off = "Off"
    case liquidAssets = "Liquid assets"
    case cashFlow = "Cash flow"

    var id: String { rawValue }
}

/// A fixed, always-visible footer showing the plan's actual final
/// balance — standalone (not nested inside LifeEventsTimelineView)
/// specifically so it can be placed OUTSIDE the outer ScrollView in
/// LifeEventsView and genuinely stay on screen, rather than requiring a
/// scroll all the way through the full timeline to see it. yearByYear
/// and startYear are passed in directly rather than reading them from a
/// LifeEventsTimelineView instance, since this needs to exist
/// independently of it.
struct EndOfPlanBalanceFooter: View {
    let yearByYear: [YearProjection]
    let startYear: Int

    var body: some View {
        if let lastYear = yearByYear.max(by: { $0.yearIndex < $1.yearIndex }) {
            HStack(alignment: .center, spacing: 12) {
                // Says "actual plan" outright: the status card above shows
                // a what-if (all work income stops at the earliest age),
                // and this is the other number — the plan as entered,
                // life events included. Naming it is what keeps the two
                // from looking like a contradiction.
                VStack(alignment: .leading, spacing: 2) {
                    Text("Balance at end of your actual plan")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(OttyTheme.textSecondary)
                    Text("\(String(startYear + lastYear.yearIndex)) · real income timeline + life events")
                        .font(.system(size: 12))
                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.8))
                }
                Spacer(minLength: 0)
                Text(lastYear.endingBalance, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(OttyTheme.cardBackground)
            .overlay(alignment: .top) {
                Rectangle().fill(Color(.separator)).frame(height: 0.5)
            }
        }
    }
}

/// One existing, already-true financial fact worth showing on the
/// timeline for context — e.g. Social Security starting, work income
/// ending, a 401(k) unlocking, a planned property sale. Computed fresh
/// from the profile every time, never persisted: these aren't editable
/// from here directly, but a fact tied to a specific asset or income
/// source (relatedAssetID/relatedIncomeSourceID) can open that entity's
/// own, real editing sheet elsewhere in the app. A fact with neither set
/// (e.g. the 401k-unlock fact, which isn't tied to any one asset) isn't
/// editable at all.
struct TimelineFact: Identifiable {
    let id = UUID()
    let icon: String
    let label: String
    let calendarYear: Int
    var relatedAssetID: UUID? = nil
    var relatedIncomeSourceID: UUID? = nil
}

/// Derives the existing financial facts worth showing alongside new life
/// events — Social Security claiming per income source, work income end
/// ages (skipping any income that continues after retirement), when each
/// owner's 401(k)/IRA opens up without a penalty, and
/// any real estate asset that already has a planned sale year set
/// elsewhere in the app. Ages convert to calendar years via each source's
/// own owner — falling back to the first person when unowned (joint),
/// the same as the projection does.
func existingTimelineFacts(profile: FinancialProfile, currentYear: Int) -> [TimelineFact] {
    var facts: [TimelineFact] = []
    let fallbackAge = profile.household.people.first?.currentAge ?? profile.household.simulationStartAge

    func age(for ownerID: UUID?) -> Int {
        profile.household.people.first(where: { $0.id == ownerID })?.currentAge ?? fallbackAge
    }

    for source in profile.incomeSources {
        let ownerName = profile.ownerName(for: source.ownerID)
        let personAge = age(for: source.ownerID)

        if source.incomeType == .socialSecurity, let claimingAge = source.socialSecurityClaimingAge {
            let year = currentYear + (claimingAge.rawValue - personAge)
            facts.append(TimelineFact(icon: "🏛️", label: "\(ownerName)'s \(profile.country.publicPensionName) starts", calendarYear: year))
        }

        if source.incomeType == .general, !source.continuesAfterRetirement, let endAge = source.endAge {
            let year = currentYear + (endAge - personAge)
            let label = source.name.hasPrefix(ownerName) ? "\(source.name) ends" : "\(ownerName)'s \(source.name) ends"
            facts.append(TimelineFact(icon: "💼", label: label, calendarYear: year, relatedIncomeSourceID: source.id))
        }
    }

    if profile.country.retirementAccountUnlockAge > 0 {
        // 59½ is the standard IRS penalty-free age; rounded up to 60 since this timeline places
        // things on whole years. Each owner's accounts open when that person gets there. Not tied
        // to any one specific asset, so not editable.
        let owners = Set(profile.assets.filter { $0.category == .retirement401k }.map(\.ownerID))
        let unlockYears = Dictionary(grouping: owners) { currentYear + profile.country.retirementAccountUnlockAge - age(for: $0) }
        for (year, ownerIDs) in unlockYears {
            let named = unlockYears.count > 1 ? "\(ownerIDs.map { profile.ownerName(for: $0) }.sorted().joined(separator: " and "))'s " : ""
            facts.append(TimelineFact(icon: "🔓", label: named + "401(k)/IRA penalty-free withdrawals", calendarYear: year))
        }
    }

    for asset in profile.assets where asset.category == .realEstate {
        guard let saleYear = asset.plannedSaleYear else { continue }
        facts.append(TimelineFact(icon: "🏠", label: "Planned sale: \(asset.name)", calendarYear: saleYear, relatedAssetID: asset.id))
    }

    return facts
}

/// One item positioned on the timeline — either a real, draggable life
/// event, the person's draggable retirement target, or a static existing
/// fact. Unifying these into one enum lets the container do stacking and
/// layout once, rather than three separate times.
private enum TimelineItem: Identifiable {
    case event(LifeEvent)
    case retirementTarget(year: Int)
    case computedRetirementAge(year: Int)
    case fact(TimelineFact)

    var id: String {
        switch self {
        case .event(let e): return "event-\(e.id)"
        case .retirementTarget: return "retirement-target"
        case .computedRetirementAge: return "computed-retirement-age"
        case .fact(let f): return "fact-\(f.id)"
        }
    }

    var calendarYear: Int {
        switch self {
        case .event(let e): return e.calendarYear
        case .retirementTarget(let year): return year
        case .computedRetirementAge(let year): return year
        case .fact(let f): return f.calendarYear
        }
    }
}

/// The vertical, drag-and-drop timeline: existing financial facts (muted,
/// fixed), placed life events (draggable, tap to edit), the person's own
/// retirement target (draggable), and — once available — the computed
/// "actually possible" retirement age given the placed events (fixed, not
/// draggable; it's an answer, not an input).
struct LifeEventsTimelineView: View {
    @Bindable var viewModel: ProfileViewModel
    /// The retirement-age solver's answer given the currently placed life
    /// events — nil while the recalculation hasn't completed yet (or
    /// there's nothing to compute), in which case no computed marker
    /// shows at all rather than a stale or placeholder one.
    var computedRetirementAge: Int?
    /// The recalculated plan's own year-by-year data — drives the spine's
    /// color segments and the scrub detail card. Empty (the default)
    /// before any recalculation has completed, in which case the spine
    /// falls back to a single neutral color throughout.
    var yearByYear: [YearProjection] = []
    /// Which chart is drawn in the lane between the spine and the tiles.
    /// Defaults to off so any other caller keeps the original full-width
    /// layout untouched.
    var chartLayer: TimelineChartLayer = .off
    /// The plan's PERMANENT run-out year index, if any (nil = the plan
    /// never permanently runs out, though it may still have temporary
    /// gaps). Every year at or after this point is a genuine, unrecovered
    /// failure — shown in red — distinct from a temporary gap that
    /// recovers, shown in amber.
    var runOutYearIndex: Int?
    var onTapEvent: (LifeEvent) -> Void
    /// Called when an editable fact (income ending, a planned sale) is
    /// tapped — the caller is expected to open that entity's own real
    /// editing sheet. Facts with no related asset/income source (like the
    /// 401k-unlock fact) never trigger this at all.
    var onTapFact: (TimelineFact) -> Void = { _ in }

    private let rowHeight: CGFloat = 46
    /// The number of years shown — the plan's own actual length (life
    /// expectancy minus current age), not a fixed guess. A hardcoded
    /// constant here previously cut the timeline off at 40 years
    /// regardless of how long someone's actual plan runs, which is why it
    /// stopped short of the plan's real end. +3 adds a little breathing
    /// room past the very last year so it isn't flush against the bottom
    /// edge and the end-of-plan summary below has room to be visible.
    private var yearsShown: Int {
        viewModel.profile.household.totalPlanYears + 1 + 3
    }

    @State private var scrubbedYearIndex: Int?

    // MARK: - Liquid-assets lane

    /// Width of the chart lane, which sits between the spine and the tiles.
    private let laneWidth: CGFloat = 96
    /// Small side margins for the timeline's content. The timeline itself
    /// runs edge to edge (the row shading bleeds to the screen edges);
    /// only the labels, spine, lane and tiles sit inside these insets.
    private let leadingInset: CGFloat = 12
    private let trailingInset: CGFloat = 12
    /// Where within a year's row the curve is sampled and its dot drawn —
    /// matches the vertical center of a compact tile (min height 40), so
    /// the dotted leader from the curve runs straight into the tile.
    private let laneSampleY: CGFloat = 20

    /// True for every chart layer — the lane's geometry (and the narrower,
    /// compact tiles it forces) is the same whichever chart fills it.
    private var isLaneOn: Bool { chartLayer != .off }

    /// Width of the year-label column. Labels are right-aligned inside it,
    /// so narrowing it moves them left and hands that room to everything
    /// after it. The spine, lane and tiles are all positioned from it, so
    /// they move together.
    private let labelColumnWidth: CGFloat = 30
    private var spineX: CGFloat { labelColumnWidth + 12 }
    private var laneOriginX: CGFloat { spineX + 4 }

    /// Where tiles start horizontally: just past the spine normally, or
    /// past the whole lane when it's showing.
    private var markerX: CGFloat { isLaneOn ? laneOriginX + laneWidth + 8 : spineX + 4 + 12 }

    /// Spendable assets only — the same definition the Home chart uses
    /// (assets that are currently available, at their equity), so real
    /// estate that hasn't been sold yet is left out. That is deliberately
    /// NOT the same number as the scrub card's "Balance" (total net
    /// worth), which is why the card shows both rows when the lane is on.
    private func liquidAssets(_ year: YearProjection) -> Double {
        year.assetSnapshots.filter { $0.isAvailable }.reduce(0) { $0 + $1.equity }
    }

    private struct LaneModel {
        /// Lane-local x (0 = the lane's left edge) per year index: the
        /// liquid-assets curve, or the income line in cash flow mode.
        var xByYearIndex: [Int: CGFloat]
        /// Cash flow mode only: the spending line. Empty otherwise.
        var spendingXByYearIndex: [Int: CGFloat] = [:]
        var gridlines: [(x: CGFloat, label: String)]
    }

    /// The lane's data for whichever layer is showing, scaled so the
    /// largest value fills the lane. nil when the lane is off, no
    /// recalculation has finished yet, or there is nothing above zero to
    /// draw.
    private var laneModel: LaneModel? {
        guard isLaneOn, !yearByYear.isEmpty else { return nil }
        switch chartLayer {
        case .off: return nil
        case .liquidAssets: return liquidAssetsLaneModel()
        case .cashFlow: return cashFlowLaneModel()
        }
    }

    private func liquidAssetsLaneModel() -> LaneModel? {
        let values = yearByYear.map { (index: $0.yearIndex, value: max(liquidAssets($0), 0)) }
        let maxValue = values.map(\.value).max() ?? 0
        guard maxValue > 0 else { return nil }

        let step = Self.gridStep(for: maxValue, candidates: Self.balanceGridSteps)
        let scaleMax = (maxValue / step).rounded(.up) * step
        let innerWidth = laneWidth - 6

        var xs: [Int: CGFloat] = [:]
        for entry in values {
            xs[entry.index] = CGFloat(entry.value / scaleMax) * innerWidth
        }
        return LaneModel(
            xByYearIndex: xs,
            gridlines: Self.laneGridlines(step: step, scaleMax: scaleMax, innerWidth: innerWidth)
        )
    }

    /// Income and spending share ONE scale, so the gap between the two
    /// lines is honest — scaled to whichever is larger anywhere in the
    /// plan. They can't share a scale with the balance: a multi-million
    /// balance would flatten a six-figure spending line into nothing,
    /// which is why these are separate layers rather than one chart.
    private func cashFlowLaneModel() -> LaneModel? {
        let rows = yearByYear.map {
            (index: $0.yearIndex, income: max($0.totalIncome, 0), spending: max($0.totalSpending, 0))
        }
        let maxValue = rows.map { max($0.income, $0.spending) }.max() ?? 0
        guard maxValue > 0 else { return nil }

        let step = Self.gridStep(for: maxValue, candidates: Self.flowGridSteps)
        let scaleMax = (maxValue / step).rounded(.up) * step
        let innerWidth = laneWidth - 6

        var incomeX: [Int: CGFloat] = [:]
        var spendingX: [Int: CGFloat] = [:]
        for row in rows {
            incomeX[row.index] = CGFloat(row.income / scaleMax) * innerWidth
            spendingX[row.index] = CGFloat(row.spending / scaleMax) * innerWidth
        }
        return LaneModel(
            xByYearIndex: incomeX,
            spendingXByYearIndex: spendingX,
            gridlines: Self.laneGridlines(step: step, scaleMax: scaleMax, innerWidth: innerWidth)
        )
    }

    private static func laneGridlines(step: Double, scaleMax: Double, innerWidth: CGFloat) -> [(x: CGFloat, label: String)] {
        var lines: [(x: CGFloat, label: String)] = []
        var gridValue = step
        while gridValue <= scaleMax + 0.5 {
            lines.append((x: CGFloat(gridValue / scaleMax) * innerWidth, label: compactDollars(gridValue)))
            gridValue += step
        }
        return lines
    }

    private static let balanceGridSteps: [Double] = [250_000, 500_000, 1_000_000, 2_000_000, 5_000_000, 10_000_000, 25_000_000]
    /// Annual flows are an order of magnitude smaller than balances, so
    /// they get their own, finer set of gridline steps.
    private static let flowGridSteps: [Double] = [25_000, 50_000, 100_000, 250_000, 500_000, 1_000_000, 2_500_000]

    /// The smallest "nice" gridline spacing that keeps it to four lines
    /// or fewer — so the lane stays readable whether the plan tops out
    /// at $800K or $30M.
    private static func gridStep(for maxValue: Double, candidates: [Double]) -> Double {
        for step in candidates where maxValue / step <= 4 {
            return step
        }
        return (candidates.last ?? 1_000_000) * 2
    }

    private static func compactDollars(_ value: Double) -> String {
        if value >= 1_000_000 {
            let millions = value / 1_000_000
            return millions.truncatingRemainder(dividingBy: 1) == 0
                ? "$\(Int(millions))M"
                : String(format: "$%.1fM", millions)
        }
        return "$\(Int(value / 1_000))K"
    }

    /// The curve in lane-local coordinates (x = 0 is the lane's left edge,
    /// y = 0 the top of the first row). `closed` adds the baseline so it
    /// can be filled; open is just the outline. Built in the same
    /// coordinate space as the rows — rather than as a separate Swift
    /// Charts view with its own plot-area insets — so it can't drift out
    /// of line with them.
    private func laneCurvePath(_ model: LaneModel, closed: Bool) -> Path {
        var path = Path()
        let indices = model.xByYearIndex.keys.sorted()
        guard let firstIndex = indices.first, let lastIndex = indices.last,
              let firstX = model.xByYearIndex[firstIndex],
              let lastX = model.xByYearIndex[lastIndex] else { return path }
        let totalHeight = CGFloat(yearsShown) * rowHeight

        if closed {
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: firstX, y: 0))
        } else {
            path.move(to: CGPoint(x: firstX, y: 0))
        }
        for index in indices {
            if let x = model.xByYearIndex[index] {
                path.addLine(to: CGPoint(x: x, y: CGFloat(index) * rowHeight + laneSampleY))
            }
        }
        path.addLine(to: CGPoint(x: lastX, y: totalHeight))
        if closed {
            path.addLine(to: CGPoint(x: 0, y: totalHeight))
            path.closeSubpath()
        }
        return path
    }

    @ViewBuilder
    private func laneView(_ model: LaneModel?) -> some View {
        let totalHeight = CGFloat(yearsShown) * rowHeight
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.white.opacity(0.55))
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color(.separator), lineWidth: 0.5)
            if let model {
                ForEach(model.gridlines.indices, id: \.self) { i in
                    Path { p in
                        p.move(to: CGPoint(x: model.gridlines[i].x, y: 0))
                        p.addLine(to: CGPoint(x: model.gridlines[i].x, y: totalHeight))
                    }
                    .stroke(Color(.separator), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                }
                if chartLayer == .cashFlow {
                    cashFlowLayer(model)
                } else {
                    laneCurvePath(model, closed: true)
                        .fill(OttyTheme.primary.opacity(0.2))
                    laneCurvePath(model, closed: false)
                        .stroke(OttyTheme.primary, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                }
            }
        }
        .frame(width: laneWidth, height: totalHeight)
        .allowsHitTesting(false)
    }

    // MARK: - Cash flow layer

    private var incomeColor: Color { Color(red: 0.361, green: 0.541, blue: 0.431) }
    private var spendingColor: Color { Color(red: 0.784, green: 0.384, blue: 0.306) }

    private struct CashFlowSample {
        var y: CGFloat
        var income: CGFloat
        var spending: CGFloat
    }

    /// One sample per year at the row's sample height, plus the first and
    /// last values extended to the top and bottom of the lane so the lines
    /// and shading run the full height.
    private func cashFlowSamples(_ model: LaneModel) -> [CashFlowSample] {
        let indices = model.xByYearIndex.keys.sorted()
        guard let first = indices.first, let last = indices.last else { return [] }
        let totalHeight = CGFloat(yearsShown) * rowHeight

        var samples: [CashFlowSample] = []
        if let income = model.xByYearIndex[first], let spending = model.spendingXByYearIndex[first] {
            samples.append(CashFlowSample(y: 0, income: income, spending: spending))
        }
        for index in indices {
            if let income = model.xByYearIndex[index], let spending = model.spendingXByYearIndex[index] {
                samples.append(CashFlowSample(y: CGFloat(index) * rowHeight + laneSampleY, income: income, spending: spending))
            }
        }
        if let income = model.xByYearIndex[last], let spending = model.spendingXByYearIndex[last] {
            samples.append(CashFlowSample(y: totalHeight, income: income, spending: spending))
        }
        return samples
    }

    /// The shading between the two lines, split by which is larger:
    /// surplus where income is to the right of spending, deficit (savings
    /// being drawn down) where spending is. Where the lines cross between
    /// two samples the segment is cut at the crossing point, so a fill
    /// never spills onto the wrong side.
    private func cashFlowFillPaths(_ samples: [CashFlowSample]) -> (surplus: Path, deficit: Path) {
        var surplus = Path()
        var deficit = Path()
        guard samples.count > 1 else { return (surplus, deficit) }

        for k in 0..<(samples.count - 1) {
            let a = samples[k]
            let b = samples[k + 1]
            let d0 = a.income - a.spending
            let d1 = b.income - b.spending

            if d0 >= 0 && d1 >= 0 {
                surplus.addPath(cashFlowQuad(a, b))
            } else if d0 <= 0 && d1 <= 0 {
                deficit.addPath(cashFlowQuad(a, b))
            } else {
                let t = d0 / (d0 - d1)
                let cx = a.income + t * (b.income - a.income)
                let cy = a.y + t * (b.y - a.y)

                var first = Path()
                first.move(to: CGPoint(x: a.income, y: a.y))
                first.addLine(to: CGPoint(x: cx, y: cy))
                first.addLine(to: CGPoint(x: a.spending, y: a.y))
                first.closeSubpath()

                var second = Path()
                second.move(to: CGPoint(x: cx, y: cy))
                second.addLine(to: CGPoint(x: b.income, y: b.y))
                second.addLine(to: CGPoint(x: b.spending, y: b.y))
                second.closeSubpath()

                if d0 > 0 {
                    surplus.addPath(first)
                    deficit.addPath(second)
                } else {
                    deficit.addPath(first)
                    surplus.addPath(second)
                }
            }
        }
        return (surplus, deficit)
    }

    private func cashFlowQuad(_ a: CashFlowSample, _ b: CashFlowSample) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: a.income, y: a.y))
        path.addLine(to: CGPoint(x: b.income, y: b.y))
        path.addLine(to: CGPoint(x: b.spending, y: b.y))
        path.addLine(to: CGPoint(x: a.spending, y: a.y))
        path.closeSubpath()
        return path
    }

    private func cashFlowLine(_ samples: [CashFlowSample], x: (CashFlowSample) -> CGFloat) -> Path {
        var path = Path()
        for (offset, sample) in samples.enumerated() {
            let point = CGPoint(x: x(sample), y: sample.y)
            if offset == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    @ViewBuilder
    private func cashFlowLayer(_ model: LaneModel) -> some View {
        let samples = cashFlowSamples(model)
        let fills = cashFlowFillPaths(samples)
        fills.surplus.fill(incomeColor.opacity(0.3))
        fills.deficit.fill(spendingColor.opacity(0.3))
        cashFlowLine(samples, x: { $0.income })
            .stroke(incomeColor, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        cashFlowLine(samples, x: { $0.spending })
            .stroke(spendingColor, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
    }

    private var cashFlowLegend: some View {
        HStack(spacing: 12) {
            legendItem(color: incomeColor, text: "Income", isFill: false)
            legendItem(color: spendingColor, text: "Spending", isFill: false)
            legendItem(color: spendingColor.opacity(0.3), text: "Drawn from savings", isFill: true)
        }
        .padding(.leading, leadingInset + spineX)
    }

    private func legendItem(color: Color, text: String, isFill: Bool) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(color)
                .frame(width: isFill ? 10 : 12, height: isFill ? 8 : 3)
            Text(text)
                .font(.system(size: 9))
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    private func scrubDot(fill: Color) -> some View {
        Circle()
            .fill(fill)
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
            .frame(width: 11, height: 11)
            .allowsHitTesting(false)
    }

    /// Above the first row: the legend (cash flow only) and the dollar
    /// labels for the gridlines, so neither collides with the lane's
    /// contents.
    @ViewBuilder
    private var laneHeader: some View {
        if isLaneOn, let model = laneModel {
            VStack(alignment: .leading, spacing: 4) {
                if chartLayer == .cashFlow {
                    cashFlowLegend
                }
                ZStack(alignment: .topLeading) {
                    ForEach(model.gridlines.indices, id: \.self) { i in
                        Text(model.gridlines[i].label)
                            .font(.system(size: 8))
                            .foregroundStyle(OttyTheme.textSecondary)
                            .frame(width: 32)
                            .offset(x: leadingInset + laneOriginX + model.gridlines[i].x - 16)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 12)
            }
            .padding(.bottom, 4)
        }
    }

    /// A dot on the curve at an item's year, with a dotted leader to its
    /// tile — what ties "this event" to "this change in the curve".
    @ViewBuilder
    private func laneLeader(dotX: CGFloat, y: CGFloat) -> some View {
        Path { p in
            p.move(to: CGPoint(x: dotX, y: y))
            p.addLine(to: CGPoint(x: markerX - 4, y: y))
        }
        .stroke(OttyTheme.primary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
        .allowsHitTesting(false)

        Circle()
            .fill(OttyTheme.primary)
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
            .frame(width: 7, height: 7)
            .position(x: dotX, y: y)
            .allowsHitTesting(false)
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var startYear: Int { currentYear }

    private var items: [TimelineItem] {
        var result: [TimelineItem] = viewModel.profile.lifeEventsPlan.events.map { .event($0) }
        result += existingTimelineFacts(profile: viewModel.profile, currentYear: currentYear).map { .fact($0) }
        if let targetYear = viewModel.profile.lifeEventsPlan.desiredRetirementYear {
            result.append(.retirementTarget(year: targetYear))
        }
        if let computedRetirementAge {
            let personAge = viewModel.profile.household.people.first?.currentAge ?? viewModel.profile.household.simulationStartAge
            result.append(.computedRetirementAge(year: currentYear + (computedRetirementAge - personAge)))
        }
        return result
    }

    /// Items grouped by calendar year, so items landing on (or snapping
    /// to) the same year stack vertically within that year's row instead
    /// of overlapping illegibly.
    private var itemsByYear: [Int: [TimelineItem]] {
        Dictionary(grouping: items, by: { $0.calendarYear })
    }

    /// The year index where the balance FIRST crosses each $250K
    /// threshold going up, keyed by yearIndex — a lightweight way to see
    /// growth at a glance without needing to scrub every year. Empty
    /// while yearByYear is empty (no recalculation yet).
    private var milestoneByYearIndex: [Int: Double] {
        guard !yearByYear.isEmpty else { return [:] }
        var milestones: [Int: Double] = [:]
        var lastCrossed: Double = 0
        for year in yearByYear.sorted(by: { $0.yearIndex < $1.yearIndex }) {
            let currentThreshold = (year.endingBalance / 250_000).rounded(.down) * 250_000
            if currentThreshold > lastCrossed && currentThreshold > 0 {
                milestones[year.yearIndex] = currentThreshold
                lastCrossed = currentThreshold
            }
        }
        return milestones
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                laneHeader

                GeometryReader { geo in
                    // Full screen width: the timeline used to be padded
                    // 20pt on each side like the cards above it, which
                    // left a lot of unused room. Now the row shading
                    // bleeds to the edges and the content sits in an
                    // inner area with a small inset.
                    let contentWidth = geo.size.width
                    let innerWidth = contentWidth - leadingInset - trailingInset
                    let markerWidth = max(innerWidth - markerX, 140)
                    let totalHeight = CGFloat(yearsShown) * rowHeight

                    ZStack(alignment: .topLeading) {
                        // Alternating year background — drawn first
                        // (bottommost), full width, purely to break up an
                        // otherwise all-white background so consecutive
                        // years are easier to tell apart at a glance.
                        ForEach(0..<yearsShown, id: \.self) { rowIndex in
                            if rowIndex % 2 == 1 {
                                Rectangle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: contentWidth, height: rowHeight)
                                    .offset(y: CGFloat(rowIndex) * rowHeight)
                            }
                        }

                        // Everything else shares ONE inner coordinate
                        // space (labels, spine, lane, leaders, tiles,
                        // scrub card), positioned with the same offset
                        // formula, so none of it can drift apart.
                        ZStack(alignment: .topLeading) {
                            // The liquid-assets lane: just past the spine,
                            // below everything else in here.
                            if isLaneOn {
                                laneView(laneModel)
                                    .offset(x: laneOriginX)
                            }

                            ForEach(0..<yearsShown, id: \.self) { rowIndex in
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(String(startYear + rowIndex))
                                        .font(.system(size: 12))
                                        .foregroundStyle(OttyTheme.textSecondary)
                                    if let milestone = milestoneByYearIndex[rowIndex] {
                                        Text(milestone, format: .currency(code: AppCurrency.code).notation(.compactName))
                                            .font(.system(size: 8, weight: .semibold))
                                            .foregroundStyle(OttyTheme.primary)
                                    }
                                }
                                .frame(width: labelColumnWidth, alignment: .trailing)
                                .offset(y: CGFloat(rowIndex) * rowHeight)
                            }

                            scrubbableSpine
                                .offset(x: spineX)

                            // Dot on the curve + dotted leader to the
                            // tile, for every year that has something on it.
                            if chartLayer == .liquidAssets, let model = laneModel {
                                ForEach(0..<yearsShown, id: \.self) { rowIndex in
                                    if itemsByYear[startYear + rowIndex] != nil,
                                       let laneX = model.xByYearIndex[rowIndex] {
                                        laneLeader(dotX: laneOriginX + laneX, y: CGFloat(rowIndex) * rowHeight + laneSampleY)
                                    }
                                }
                            }

                            ForEach(0..<yearsShown, id: \.self) { rowIndex in
                                let year = startYear + rowIndex
                                if let rowItems = itemsByYear[year] {
                                    itemStack(rowItems, markerWidth: markerWidth)
                                        .offset(x: markerX, y: CGFloat(rowIndex) * rowHeight)
                                        .opacity(scrubbedYearIndex == nil ? 1 : 0.3)
                                }
                            }

                            // While scrubbing, a larger dot rides the
                            // curve at the scrubbed year.
                            if let scrubbedYearIndex, let model = laneModel,
                               let laneX = model.xByYearIndex[scrubbedYearIndex] {
                                scrubDot(fill: chartLayer == .cashFlow ? incomeColor : OttyTheme.textPrimary)
                                    .position(x: laneOriginX + laneX, y: CGFloat(scrubbedYearIndex) * rowHeight + laneSampleY)
                                if let spendingX = model.spendingXByYearIndex[scrubbedYearIndex] {
                                    scrubDot(fill: spendingColor)
                                        .position(x: laneOriginX + spendingX, y: CGFloat(scrubbedYearIndex) * rowHeight + laneSampleY)
                                }
                            }

                            // The card is attached as an OVERLAY on a
                            // zero-size anchor, never as a sized child of
                            // this ZStack. As a child it extended the
                            // ZStack's bounds upward (its bottom edge was
                            // anchored at the scrub point), and the
                            // ZStack then shifted ALL the rows down by the
                            // card's height inside its fixed frame — the
                            // "chart jumps down" while scrubbing. An
                            // overlay never contributes to its base view's
                            // size, so nothing moves.
                            if let scrubbedYearIndex {
                                Color.clear
                                    .frame(width: 0, height: 0)
                                    .overlay(alignment: .bottomLeading) {
                                        scrubDetailCard(atIndex: scrubbedYearIndex)
                                    }
                                    .offset(x: spineX + 16, y: CGFloat(scrubbedYearIndex) * rowHeight - 14)
                            }
                        }
                        .frame(width: innerWidth, height: totalHeight, alignment: .topLeading)
                        .offset(x: leadingInset)
                    }
                    .frame(width: contentWidth, height: totalHeight, alignment: .topLeading)
                }
                .frame(height: CGFloat(yearsShown) * rowHeight)
            }
            // Vertical only — no horizontal padding, so the timeline
            // spans the full screen width.
            .padding(.vertical, 20)
        }
    }

    /// The color-coded spine, replacing the plain grey divider line —
    /// segmented per year (sage = on track, amber = a shortfall that
    /// year), and draggable along its own length to scrub through
    /// per-year detail without needing to tap anything.
    private var scrubbableSpine: some View {
        VStack(spacing: 0) {
            ForEach(0..<yearsShown, id: \.self) { rowIndex in
                Rectangle()
                    .fill(segmentColor(atIndex: rowIndex))
                    .frame(width: 4, height: rowHeight)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
        // A much wider invisible hit-area than the visible 4pt line, so
        // scrubbing doesn't require pixel-precise touches.
        .frame(width: 28, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let index = max(0, min(yearsShown - 1, Int((value.location.y / rowHeight).rounded())))
                    scrubbedYearIndex = index
                }
                .onEnded { _ in
                    scrubbedYearIndex = nil
                }
        )
    }

    /// A year's color reflects its real status: sage when on track, amber
    /// for a temporary shortfall that recovers, and red once the plan has
    /// PERMANENTLY run out (runOutYearIndex and beyond) — a genuinely
    /// different, worse outcome that shouldn't look the same as a
    /// temporary gap. Falls back to a single neutral color throughout
    /// when yearByYear is empty (recalculation hasn't completed, or
    /// there's nothing to show yet).
    private func segmentColor(atIndex index: Int) -> Color {
        guard !yearByYear.isEmpty else { return Color(.separator) }
        if let runOutYearIndex, index >= runOutYearIndex {
            return Color(red: 0.812, green: 0.361, blue: 0.318)
        }
        guard let year = yearByYear.first(where: { $0.yearIndex == index }) else { return Color(.separator) }
        return year.unmetShortfall > 1
            ? Color(red: 0.831, green: 0.588, blue: 0.353)
            : Color(red: 0.361, green: 0.541, blue: 0.431)
    }

    /// The scrub detail card's content. Where it sits is decided at the
    /// call site: the SCRUB POINT is the card's bottom-left corner, so it
    /// extends upward and away from the finger doing the scrubbing instead
    /// of appearing right behind it, with a small margin so it doesn't sit
    /// flush against the thumb. (The card's height varies — a shortfall
    /// year has an extra row — which is why it's anchored by its bottom
    /// edge rather than positioned from a computed height.)
    @ViewBuilder
    private func scrubDetailCard(atIndex index: Int) -> some View {
        if let year = yearByYear.first(where: { $0.yearIndex == index }) {
            let hasShortfall = year.unmetShortfall > 1
            VStack(alignment: .leading, spacing: 10) {
                Text("\(String(startYear + index))\(hasShortfall ? " — shortfall year" : "")")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                scrubDetailRow(label: "Balance", value: year.endingBalance, valueColor: .white)
                if chartLayer == .liquidAssets {
                    scrubDetailRow(label: "Liquid assets", value: liquidAssets(year), valueColor: .white)
                }
                scrubDetailRow(label: "Income", value: year.totalIncome, valueColor: .white)
                if chartLayer == .cashFlow {
                    // Both flows always, plus the net between them — the
                    // sign of that net is exactly what the lane's shading
                    // shows, so the card and the chart read the same way.
                    let net = year.totalIncome - year.totalSpending
                    scrubDetailRow(label: "Spending", value: year.totalSpending, valueColor: .white)
                    scrubDetailRow(label: "Net", value: net, valueColor: net >= 0 ? .white : Color(red: 0.941, green: 0.690, blue: 0.541))
                    if hasShortfall {
                        scrubDetailRow(label: "Shortfall", value: -year.unmetShortfall, valueColor: Color(red: 0.941, green: 0.690, blue: 0.541))
                    }
                } else if hasShortfall {
                    scrubDetailRow(label: "Shortfall", value: -year.unmetShortfall, valueColor: Color(red: 0.941, green: 0.690, blue: 0.541))
                } else {
                    scrubDetailRow(label: "Spending", value: year.totalSpending, valueColor: .white)
                }
            }
            .padding(16)
            .background(OttyTheme.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .frame(width: 220, alignment: .leading)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func scrubDetailRow(label: String, value: Double, valueColor: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
            Text(value, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(valueColor)
        }
    }

    @ViewBuilder
    private func itemStack(_ rowItems: [TimelineItem], markerWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(rowItems) { item in
                itemCard(item, markerWidth: markerWidth)
            }
        }
    }

    @ViewBuilder
    private func itemCard(_ item: TimelineItem, markerWidth: CGFloat) -> some View {
        switch item {
        case .event(let event):
            DraggableTimelineMarker(
                calendarYear: event.calendarYear,
                rowHeight: rowHeight,
                onCommitYear: { newYear in
                    updateEventYear(event, to: newYear)
                },
                onTap: { onTapEvent(event) }
            ) {
                markerContent(icon: event.icon, title: event.name, isAccent: true, width: markerWidth)
            }

        case .retirementTarget(let year):
            DraggableTimelineMarker(
                calendarYear: year,
                rowHeight: rowHeight,
                onCommitYear: { newYear in
                    viewModel.profile.lifeEventsPlan.desiredRetirementYear = newYear
                    viewModel.save()
                }
            ) {
                markerContent(icon: "🎯", title: "Your target: retire \(currentYear == year ? "now" : "in \(year)")", isAccent: true, width: markerWidth)
            }

        case .computedRetirementAge(let year):
            computedMarkerContent(icon: "✓", title: "Actually possible: \(year)", width: markerWidth)

        case .fact(let fact):
            if fact.relatedAssetID != nil || fact.relatedIncomeSourceID != nil {
                Button {
                    onTapFact(fact)
                } label: {
                    markerContent(icon: fact.icon, title: fact.label, isAccent: false, width: markerWidth)
                }
                .buttonStyle(.plain)
            } else {
                markerContent(icon: fact.icon, title: fact.label, isAccent: false, width: markerWidth)
            }
        }
    }

    /// Non-accent (existing-fact) tiles are white with a visible border,
    /// not a grey fill — a grey tile on top of the alternating grey row
    /// background had almost no contrast, making it hard to tell the tile
    /// apart from the page behind it. White-with-border reads as "a card
    /// sitting on the page" consistently, on both the white and shaded
    /// rows. Sizing (padding, font sizes) increased throughout for
    /// legibility and an easier touch target.
    @ViewBuilder
    private func markerContent(icon: String, title: String, isAccent: Bool, width: CGFloat) -> some View {
        HStack(spacing: isLaneOn ? 8 : 10) {
            Text(icon).font(.system(size: isLaneOn ? 16 : 18))
            Text(title)
                .font(.system(size: isLaneOn ? 13 : 14, weight: isAccent ? .bold : .medium))
                .foregroundStyle(isAccent ? Color(red: 0.541, green: 0.353, blue: 0.165) : OttyTheme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(isLaneOn ? 0.85 : 1)
        }
        .padding(.horizontal, isLaneOn ? 12 : 14)
        .padding(.vertical, isLaneOn ? 9 : 12)
        .frame(width: width, alignment: .leading)
        // With the lane on, tiles sit at least 40pt tall so their vertical
        // center lines up with the curve's dot and its dotted leader.
        .frame(minHeight: isLaneOn ? 40 : nil)
        .background(isAccent ? Color(red: 1.0, green: 0.98, blue: 0.93) : Color(.systemBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isAccent ? Color(red: 0.757, green: 0.475, blue: 0.239) : Color(.separator), lineWidth: 1.2)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// The computed "actually possible" marker — sage-tinted to read as an
    /// answer the plan produced, distinct from both the terracotta
    /// user-placed markers and the neutral existing-fact ones. Not
    /// wrapped in DraggableTimelineMarker: it's a result, not an input.
    @ViewBuilder
    private func computedMarkerContent(icon: String, title: String, width: CGFloat) -> some View {
        HStack(spacing: isLaneOn ? 8 : 10) {
            Text(icon).font(.system(size: isLaneOn ? 16 : 18))
            Text(title)
                .font(.system(size: isLaneOn ? 13 : 14, weight: .bold))
                .foregroundStyle(Color(red: 0.165, green: 0.290, blue: 0.243))
                .lineLimit(2)
                .minimumScaleFactor(isLaneOn ? 0.85 : 1)
        }
        .padding(.horizontal, isLaneOn ? 12 : 14)
        .padding(.vertical, isLaneOn ? 9 : 12)
        .frame(width: width, alignment: .leading)
        .frame(minHeight: isLaneOn ? 40 : nil)
        .background(Color(red: 0.894, green: 0.929, blue: 0.894))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(red: 0.239, green: 0.420, blue: 0.373), lineWidth: 1.2)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func updateEventYear(_ event: LifeEvent, to newYear: Int) {
        guard let index = viewModel.profile.lifeEventsPlan.events.firstIndex(where: { $0.id == event.id }) else { return }
        viewModel.profile.lifeEventsPlan.events[index].calendarYear = newYear
        viewModel.save()
    }
}

/// Wraps any marker content with tap-to-edit AND long-press-then-drag,
/// as two independent, coexisting gesture recognizers rather than a
/// nested Button competing with a parent .gesture() for exclusive
/// ownership of the touch — that competition is what caused the previous
/// version to stop responding to either interaction reliably.
/// .simultaneousGesture() is the deliberate choice here: unlike
/// .gesture(), it doesn't claim the touch stream exclusively, so a quick
/// tap can be recognized by .onTapGesture while a genuine hold-and-move
/// is separately recognized by the long-press-then-drag sequence — the
/// same underlying pattern behind iOS's own long-press-to-rearrange
/// interactions (home screen icons, list reordering).
private struct DraggableTimelineMarker<Content: View>: View {
    let calendarYear: Int
    let rowHeight: CGFloat
    let onCommitYear: (Int) -> Void
    var onTap: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    @State private var dragOffset: CGFloat = 0
    @State private var isDragging = false
    /// True from the moment the long press succeeds until release —
    /// covers both "held but not yet moved" and "actively dragging," so
    /// the lifted/faded visual feedback appears immediately on a
    /// successful long press, not only once movement starts.
    @State private var isPrimed = false

    private var yearsOffset: Int {
        Int((dragOffset / rowHeight).rounded())
    }

    private var liveYear: Int {
        calendarYear + yearsOffset
    }

    var body: some View {
        content()
            .opacity(isPrimed ? 0.6 : 1)
            .scaleEffect(isPrimed ? 1.05 : 1)
            .offset(y: isDragging ? dragOffset : 0)
            .overlay(alignment: .topTrailing) {
                if isDragging {
                    Text("Snaps to \(String(liveYear))")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(OttyTheme.textPrimary)
                        .clipShape(Capsule())
                        .offset(y: -28)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onTap?()
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35)
                    .onEnded { _ in
                        isPrimed = true
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { value in
                        // .second's associated drag value is nil for the
                        // instant right after the long press succeeds but
                        // before any actual movement — only track offset
                        // once real drag data exists.
                        if case .second(true, let drag) = value, let drag {
                            isDragging = true
                            dragOffset = drag.translation.height
                        }
                    }
                    .onEnded { value in
                        if case .second(true, let drag) = value, let drag {
                            let finalYear = calendarYear + Int((drag.translation.height / rowHeight).rounded())
                            if finalYear != calendarYear {
                                onCommitYear(finalYear)
                            }
                        }
                        isDragging = false
                        isPrimed = false
                        dragOffset = 0
                    }
            )
            .animation(.easeOut(duration: 0.15), value: isPrimed)
            .animation(.interactiveSpring(), value: isDragging)
            .zIndex(isDragging ? 1 : 0)
    }
}
