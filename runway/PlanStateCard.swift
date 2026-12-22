import SwiftUI
import Charts

// MARK: - Home card: one card, five states

struct PlanStateCard: View {
    let summary: PlanStateSummary
    let goal: RetirementGoal
    var onOpenDetail: () -> Void = {}
    var onChangeTarget: () -> Void = {}
    /// Tapping the card opens the Why screen.
    var onOpenWhy: (() -> Void)? = nil

    private typealias Calc = PlanStateCalculator

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(alignment: .leading, spacing: 8) {
                Text(headline)
                    .font(OttyTheme.headline(30))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subline)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if summary.state != .notSupported {
                leftAtEnd
            }

            if let action = actionText {
                Button(action: onOpenDetail) {
                    HStack(alignment: .top, spacing: 8) {
                        if summary.state == .bridgeableGap {
                            Circle().fill(Self.amber).frame(width: 8, height: 8).padding(.top, 5)
                        }
                        Text(action)
                            .font(.system(size: 14, weight: .semibold))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).padding(.top, 2)
                    }
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }

            if let onOpenWhy {
                Button(action: onOpenWhy) {
                    HStack(spacing: 4) {
                        Text(whyLabel)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 26)
        )
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .onTapGesture { onOpenWhy?() }
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 6) {
            Circle().fill(dotColor).frame(width: 8, height: 8)
            Text(stateLabel)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Spacer()
            if case .target = summary.framing {
                Button("Change age", action: onChangeTarget)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .buttonStyle(.plain)
            } else {
                Text(goal.goalType == .leaveInheritance ? "Goal: leave \(Calc.compactMoney(goal.inheritanceAmount))" : "Goal: spend it all")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var leftAtEnd: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Left at \(summary.endAge)")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
            Text(Calc.compactMoney(summary.leftAtEnd))
                .font(OttyTheme.headline(22))
                .foregroundStyle(.white)
            if summary.isInheritanceGoal {
                Text("goal \(Calc.compactMoney(summary.goalAmount))")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.18)).frame(height: 1) }
    }

    // MARK: Words

    private var stopHeadline: String {
        switch summary.framing {
        case .target(let age): return "You can stop at \(age)"
        case .earliest(let age): return age <= summary.currentAge ? "You could stop now" : "You could stop at \(age)"
        case .lasts: return "Your money lasts past \(summary.endAge)"
        }
    }

    /// Also used on the Explore tab's plan banner.
    var headline: String {
        switch summary.state {
        case .comfortable, .bridgeableGap: return stopHeadline
        case .tight:
            if case .lasts = summary.framing { return "Your money lasts to \(summary.endAge), just" }
            return stopHeadline + ", just"
        case .unbridgeableGap: return "Cash runs out in \(String(summary.gap?.startYear ?? summary.currentYear))"
        case .notSupported: return "Money runs out at \(summary.runOutAge ?? summary.endAge)"
        }
    }

    /// Also used as the intro line on the Why screen.
    var subline: String {
        let cushion = summary.cushionYears ?? 0
        switch summary.state {
        case .comfortable:
            let room = cushion > PlanStateSummary.plentyYears
                ? "plenty to spare"
                : "about \(Int(cushion.rounded())) year\(Int(cushion.rounded()) == 1 ? "" : "s") of spending to spare"
            if case .lasts = summary.framing { return "Every year is paid for, with \(room)." }
            return "Money lasts past \(summary.endAge) with \(room)."
        case .tight:
            if summary.isInheritanceGoal && summary.leftAtEnd < summary.goalAmount {
                return "Money lasts, but leaves \(Calc.compactMoney(summary.leftAtEnd)) of your \(Calc.compactMoney(summary.goalAmount)) goal."
            }
            return "Money lasts to \(summary.endAge) with less than a year of spending left over."
        case .bridgeableGap:
            return "Money lasts past \(summary.endAge)."
        case .unbridgeableGap:
            guard let gap = summary.gap else { return "" }
            return "Long term it recovers, but for \(gap.years) year\(gap.years == 1 ? "" : "s") nothing can pay the bills: about \(Calc.compactMoney(gap.totalShort)) short."
        case .notSupported:
            let runOutAge = summary.runOutAge ?? summary.endAge
            let early = summary.endAge - runOutAge
            return "In \(String(summary.runOutYear ?? summary.currentYear)), \(early) year\(early == 1 ? "" : "s") before \(summary.endAge)."
        }
    }

    private var whyLabel: String {
        switch summary.state {
        case .comfortable, .tight, .bridgeableGap: return "Why on track"
        case .unbridgeableGap, .notSupported: return "See why"
        }
    }

    private var actionText: String? {
        switch summary.state {
        case .comfortable, .tight: return nil
        case .bridgeableGap:
            guard let gap = summary.gap else { return nil }
            let what: String
            switch gap.bridges.first(where: \.covers)?.kind {
            case .sellHome: what = "Your home can cover it."
            case .early401k: what = "Your 401(k) can cover it."
            case .both: what = "Your home and 401(k) can cover it."
            case nil: what = ""
            }
            return "Cash runs short \(PlanStateText.yearSpan(gap)) (about \(Calc.compactMoney(gap.totalShort))). \(what) Choose how"
        case .unbridgeableGap: return "See ways through"
        case .notSupported: return summary.waysThrough.isEmpty ? "See what would change it" : "\(summary.waysThrough.count == 1 ? "A way" : "\(summary.waysThrough.count) ways") back"
        }
    }

    /// Also used by the widget.
    var stateLabel: String {
        switch summary.state {
        case .comfortable:
            switch summary.framing {
            case .target(let age): return "On track · target \(age)"
            case .earliest: return "On track · as soon as you can"
            case .lasts: return "On track"
            }
        case .tight: return "On track · tight"
        case .bridgeableGap: return "On track · one thing to plan"
        case .unbridgeableGap: return "Not on track yet"
        case .notSupported: return "Not on track"
        }
    }

    // MARK: Colour

    static let amber = Color(red: 0.984, green: 0.812, blue: 0.494)

    private var dotColor: Color {
        switch summary.state {
        case .comfortable, .bridgeableGap: return Color(red: 0.722, green: 0.863, blue: 0.773)
        case .tight, .unbridgeableGap: return Self.amber
        case .notSupported: return Color(red: 0.953, green: 0.686, blue: 0.651)
        }
    }

    /// Also the colour of the Explore tab's plan banner.
    var gradient: [Color] {
        switch summary.state {
        case .comfortable, .tight, .bridgeableGap:
            return [Color(red: 0.290, green: 0.478, blue: 0.408), Color(red: 0.110, green: 0.200, blue: 0.169)]
        case .unbridgeableGap:
            return [Color(red: 0.612, green: 0.478, blue: 0.243), Color(red: 0.290, green: 0.157, blue: 0.078)]
        case .notSupported:
            return [Color(red: 0.545, green: 0.267, blue: 0.216), Color(red: 0.239, green: 0.114, blue: 0.090)]
        }
    }
}

enum PlanStateText {
    /// "2030–34", or "2030" for a single year.
    static func yearSpan(_ gap: GapAnalysis) -> String {
        guard gap.endYear != gap.startYear else { return String(gap.startYear) }
        let end = gap.endYear / 100 == gap.startYear / 100 ? String(format: "%02d", gap.endYear % 100) : String(gap.endYear)
        return "\(String(gap.startYear))–\(end)"
    }
}

// MARK: - Lean years chart

struct LeanYearsChart: View {
    let gap: GapAnalysis

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bills over income each year")
                .ottyEyebrow()
            Chart(gap.leanYears) { year in
                BarMark(
                    x: .value("Year", String(year.year)),
                    y: .value("Short", year.short)
                )
                .foregroundStyle(OttyTheme.warning.opacity(0.85))
                .cornerRadius(4)
                .annotation(position: .top) {
                    if gap.leanYears.count <= 8 {
                        Text(PlanStateCalculator.compactMoney(year.short))
                            .font(.system(size: 12))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 150)
            Text("\(PlanStateCalculator.compactMoney(gap.totalShort)) in total")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
        }
        .ottyCard()
    }
}
