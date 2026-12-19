import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Colours (the app's palette, repeated here because the widget is its own small program)

enum WColor {
    static let card = Color(red: 0.99, green: 0.98, blue: 0.965)
    static let primary = Color(red: 0.239, green: 0.420, blue: 0.369)
    static let ink = Color(red: 0.098, green: 0.157, blue: 0.184)
    static let secondary = Color(red: 0.29, green: 0.353, blue: 0.333)
    static let warning = Color(red: 0.82, green: 0.35, blue: 0.32)
    static let track = Color(red: 0.88, green: 0.895, blue: 0.885)
    static let amber = Color(red: 0.80, green: 0.56, blue: 0.16)

    static func tone(_ tone: OttyPlanSnapshot.Tone) -> Color {
        switch tone {
        case .good: return primary
        case .watch: return amber
        case .bad: return warning
        }
    }

    static func gradient(_ tone: OttyPlanSnapshot.Tone) -> [Color] {
        switch tone {
        case .good: return [Color(red: 0.290, green: 0.478, blue: 0.408), Color(red: 0.110, green: 0.200, blue: 0.169)]
        case .watch: return [Color(red: 0.612, green: 0.478, blue: 0.243), Color(red: 0.290, green: 0.157, blue: 0.078)]
        case .bad: return [Color(red: 0.545, green: 0.267, blue: 0.216), Color(red: 0.239, green: 0.114, blue: 0.090)]
        }
    }
}

// MARK: - Words

enum WWords {
    static func big(_ e: OttyEntry) -> String {
        OttyMoney.format(e.week.isOver ? e.week.overBy : e.week.left, code: e.code)
    }

    static func under(_ e: OttyEntry) -> String {
        e.week.isOver ? "over this week" : "left of \(OttyMoney.format(e.week.target, code: e.code))"
    }

    static func detail(_ e: OttyEntry) -> String {
        let w = e.week
        if w.isOver { return "New week starts \(w.weekEnd.formatted(.dateTime.weekday(.wide)))" }
        if w.daysLeft == 1 { return "\(OttyMoney.format(w.left, code: e.code)) for today" }
        return "\(OttyMoney.format(w.perDayLeft, code: e.code)) a day · \(w.daysLeft) days"
    }

    static func emptyMessage(_ e: OttyEntry) -> String {
        e.context.hasCompletedSetup
            ? "Add your day-to-day spending in Otty to get a weekly target."
            : "Open Otty to set up your plan."
    }
}

// MARK: - "This week"

struct WeekWidgetView: View {
    let entry: OttyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(OttyLink.week)
            .containerBackground(for: .widget) { WColor.card }
    }

    @ViewBuilder private var content: some View {
        if !entry.hasTarget {
            switch family {
            case .accessoryInline: Text("Otty: set a weekly target")
            case .accessoryCircular: Image(systemName: "plus.circle")
            case .accessoryRectangular: Text(WWords.emptyMessage(entry)).font(.system(size: 13))
            default: EmptyWidget(entry: entry)
            }
        } else {
            switch family {
            case .systemSmall: SmallWeek(entry: entry)
            case .systemMedium: MediumWeek(entry: entry)
            case .systemLarge: LargeWeek(entry: entry)
            case .accessoryCircular: CircularWeek(entry: entry)
            case .accessoryRectangular: RectangularWeek(entry: entry)
            case .accessoryInline:
                Text(entry.week.isOver ? "\(WWords.big(entry)) over this week" : "\(WWords.big(entry)) left this week")
            default: SmallWeek(entry: entry)
            }
        }
    }
}

private struct EmptyWidget: View {
    let entry: OttyEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("This week").font(.system(size: 13, weight: .semibold)).foregroundStyle(WColor.secondary)
            Spacer()
            Text(WWords.emptyMessage(entry))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(WColor.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Spent so far, with a tick where an even pace would be by the end of today.
private struct WBar: View {
    let week: WeekSummary
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let pace = week.target > 0 ? min(week.paceByToday / week.target, 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(WColor.track)
                Capsule()
                    .fill(week.isOver ? WColor.warning : WColor.primary)
                    .frame(width: max(week.fractionSpent * w, week.spent > 0 ? height : 0))
                    .widgetAccentable()
                if !week.isOver && week.daysLeft > 1 {
                    Rectangle()
                        .fill(WColor.ink.opacity(0.35))
                        .frame(width: 2, height: height + 6)
                        .offset(x: pace * w - 1)
                }
            }
        }
        .frame(height: height)
    }
}

private struct Header: View {
    let entry: OttyEntry
    var showPlan: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            Text("This week")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WColor.secondary)
            Spacer(minLength: 4)
            if showPlan, let plan = entry.context.plan {
                Circle().fill(WColor.tone(plan.tone)).frame(width: 7, height: 7)
                Text(plan.label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(WColor.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct AmountBlock: View {
    let entry: OttyEntry
    var size: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(WWords.big(entry))
                .font(.system(size: size, weight: .semibold, design: .serif))
                .foregroundStyle(entry.week.isOver ? WColor.warning : WColor.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(WWords.under(entry))
                .font(.system(size: 12))
                .foregroundStyle(WColor.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// The detail line, or "Added €20 · Undo" right after a tap.
private struct DetailOrUndo: View {
    let entry: OttyEntry

    var body: some View {
        if entry.canUndo, let last = entry.lastEntry {
            Button(intent: UndoLastSpendingIntent()) {
                HStack(spacing: 4) {
                    Text("Added \(OttyMoney.format(last.amount, code: entry.code))")
                        .foregroundStyle(WColor.secondary)
                    Text("Undo")
                        .fontWeight(.semibold)
                        .foregroundStyle(WColor.primary)
                }
                .font(.system(size: 12))
                .lineLimit(1)
            }
            .buttonStyle(.plain)
        } else {
            Text(WWords.detail(entry))
                .font(.system(size: 12))
                .foregroundStyle(WColor.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

private struct QuickButton: View {
    let amount: Int
    let code: String
    var height: CGFloat = 34

    var body: some View {
        Button(intent: LogSpendingIntent(amount: amount)) {
            Text(OttyMoney.plus(amount, code: code))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(WColor.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(WColor.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private let quickAmounts = [5, 10, 20, 50]

private struct SmallWeek: View {
    let entry: OttyEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 4) {
                Text("This week")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(WColor.secondary)
                Spacer(minLength: 0)
                Button(intent: LogSpendingIntent(amount: 10)) {
                    Text(OttyMoney.plus(10, code: entry.code))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(WColor.primary, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            AmountBlock(entry: entry)
            WBar(week: entry.week)
            DetailOrUndo(entry: entry)
        }
    }
}

private struct MediumWeek: View {
    let entry: OttyEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Header(entry: entry)
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Spacer(minLength: 0)
                    AmountBlock(entry: entry)
                    WBar(week: entry.week)
                    DetailOrUndo(entry: entry)
                }
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        QuickButton(amount: quickAmounts[0], code: entry.code)
                        QuickButton(amount: quickAmounts[1], code: entry.code)
                    }
                    GridRow {
                        QuickButton(amount: quickAmounts[2], code: entry.code)
                        QuickButton(amount: quickAmounts[3], code: entry.code)
                    }
                }
                .frame(width: 128)
            }
        }
    }
}

private struct LargeWeek: View {
    let entry: OttyEntry

    private var maxDay: Double {
        max(entry.week.dailySpent.max() ?? 0, entry.week.dailyTarget * 1.5, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Header(entry: entry, showPlan: false)
            HStack(alignment: .bottom) {
                AmountBlock(entry: entry, size: 34)
                Spacer()
                Text("\(OttyMoney.format(entry.week.spent, code: entry.code)) spent")
                    .font(.system(size: 13))
                    .foregroundStyle(WColor.secondary)
            }
            WBar(week: entry.week, height: 10)
            DetailOrUndo(entry: entry)

            // Day by day, with a dashed line at an even day's share.
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(0..<7, id: \.self) { i in
                        let value = entry.week.dailySpent[i]
                        let isToday = i == entry.week.todayIndex
                        VStack(spacing: 4) {
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(WColor.track.opacity(0.6))
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(WColor.primary)
                                    .frame(height: value > 0 ? max(CGFloat(value / maxDay) * 64, 6) : 0)
                                    .widgetAccentable()
                            }
                            .frame(width: 22, height: 64)
                            .frame(maxWidth: .infinity)
                            Text(entry.week.weekdayLetters[i])
                                .font(.system(size: 11, weight: isToday ? .bold : .regular))
                                .foregroundStyle(isToday ? WColor.ink : WColor.secondary)
                        }
                    }
                }
                GeometryReader { geo in
                    let y = 64 - CGFloat(entry.week.dailyTarget / maxDay) * 64
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                    .stroke(WColor.ink.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                .frame(height: 64 + 15, alignment: .top)
            }
            .frame(height: 80)

            HStack(spacing: 6) {
                ForEach(quickAmounts, id: \.self) { QuickButton(amount: $0, code: entry.code, height: 36) }
            }

            if let plan = entry.context.plan {
                Link(destination: OttyLink.plan) {
                    HStack(spacing: 8) {
                        Circle().fill(WColor.tone(plan.tone)).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(plan.headline)
                                .font(.system(size: 15, weight: .semibold, design: .serif))
                                .foregroundStyle(WColor.ink)
                                .lineLimit(1)
                            Text(plan.label)
                                .font(.system(size: 12))
                                .foregroundStyle(WColor.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if let label = plan.leftAtEndLabel, let value = plan.leftAtEndValue {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(value)
                                    .font(.system(size: 15, weight: .semibold, design: .serif))
                                    .foregroundStyle(WColor.ink)
                                Text(label).font(.system(size: 12)).foregroundStyle(WColor.secondary)
                            }
                        }
                    }
                    .padding(.top, 10)
                    .overlay(alignment: .top) { Rectangle().fill(WColor.track).frame(height: 1) }
                }
            }
        }
    }
}

// MARK: Lock Screen

private struct CircularWeek: View {
    let entry: OttyEntry
    var body: some View {
        let left = entry.week.target > 0 ? max(entry.week.left, 0) / entry.week.target : 0
        Gauge(value: left) {
            Text("Week")
        } currentValueLabel: {
            Text(entry.week.isOver ? "−\(Int(entry.week.overBy.rounded()))" : "\(Int(max(entry.week.left, 0).rounded()))")
                .minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }
}

private struct RectangularWeek: View {
    let entry: OttyEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.week.isOver ? "\(WWords.big(entry)) over" : "\(WWords.big(entry)) left")
                .font(.system(size: 16, weight: .semibold))
                .widgetAccentable()
            Gauge(value: entry.week.fractionSpent) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
            Text(WWords.detail(entry))
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - "Your plan"

struct PlanWidgetView: View {
    let entry: OttyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let plan = entry.context.plan {
                switch family {
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.headline).font(.system(size: 15, weight: .semibold)).widgetAccentable()
                            .lineLimit(2)
                        Text(plan.label).font(.system(size: 12)).lineLimit(1)
                    }
                default:
                    PlanCard(plan: plan, family: family)
                }
            } else {
                Text(entry.context.hasCompletedSetup ? "Open Otty to see your plan." : "Open Otty to set up your plan.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(family == .accessoryRectangular ? Color.primary : .white)
            }
        }
        .widgetURL(OttyLink.plan)
        .containerBackground(for: .widget) {
            LinearGradient(colors: WColor.gradient(entry.context.plan?.tone ?? .good),
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

private struct PlanCard: View {
    let plan: OttyPlanSnapshot
    let family: WidgetFamily

    private var dot: Color {
        switch plan.tone {
        case .good: return Color(red: 0.722, green: 0.863, blue: 0.773)
        case .watch: return Color(red: 0.984, green: 0.812, blue: 0.494)
        case .bad: return Color(red: 0.953, green: 0.686, blue: 0.651)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle().fill(dot).frame(width: 7, height: 7)
                Text(plan.label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Text(plan.headline)
                .font(.system(size: family == .systemSmall ? 21 : 26, weight: .semibold, design: .serif))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(3)
            if let label = plan.leftAtEndLabel, let value = plan.leftAtEndValue {
                HStack(alignment: .firstTextBaseline) {
                    Text(label).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    Spacer(minLength: 4)
                    Text(value).font(.system(size: 16, weight: .semibold, design: .serif)).foregroundStyle(.white)
                }
                .padding(.top, 6)
                .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.2)).frame(height: 1) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
