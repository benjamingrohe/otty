import WidgetKit
import SwiftUI

// Otty's widgets:
//  - "This week": day-to-day spending against the weekly target, with buttons to log a purchase.
//    Home Screen (small, medium, large) and Lock Screen (circle, rectangle, inline).
//  - "Your plan": the Home "how you're doing" card. Home Screen (small, medium) and Lock Screen.

@main
struct OttyWidgetBundle: WidgetBundle {
    var body: some Widget {
        WeekSpendingWidget()
        PlanStatusWidget()
    }
}

// MARK: - Timeline

struct OttyEntry: TimelineEntry {
    let date: Date
    let week: WeekSummary
    let context: OttyWidgetContext
    let lastEntry: SpendEntry?

    var code: String { context.currencyCode }
    var hasTarget: Bool { week.target > 0 }

    /// A tap on the widget can be undone for a few minutes.
    var canUndo: Bool {
        guard let lastEntry else { return false }
        let age = date.timeIntervalSince(lastEntry.date)
        return age >= -60 && age <= OttySharedStore.undoWindow
    }

    static func make(at date: Date, entries: [SpendEntry], context: OttyWidgetContext) -> OttyEntry {
        OttyEntry(
            date: date,
            week: WeekSummary.make(entries: entries, monthlyDayToDay: context.monthlyDayToDay, now: date),
            context: context,
            lastEntry: entries.max(by: { $0.date < $1.date })
        )
    }

    /// Shown in the widget gallery and while loading.
    static var sample: OttyEntry {
        let now = Date()
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let entries = [62.0, 18, 41, 9].enumerated().map { i, amount in
            SpendEntry(date: min(cal.date(byAdding: .day, value: i, to: start)!.addingTimeInterval(13 * 3600), now), amount: amount)
        }
        let code = Locale.current.currency?.identifier ?? "EUR"
        let context = OttyWidgetContext(
            monthlyDayToDay: 1_400,
            currencyCode: code,
            plan: OttyPlanSnapshot(tone: .good, label: "On track · target 62", headline: "You can stop at 62",
                                   leftAtEndLabel: "Left at 90", leftAtEndValue: OttyMoney.symbol(code: code) + "412k"),
            hasCompletedSetup: true
        )
        return OttyEntry(date: now, week: WeekSummary.make(entries: entries, monthlyDayToDay: 1_400, now: now),
                         context: context, lastEntry: nil)
    }
}

struct OttyProvider: TimelineProvider {
    func placeholder(in context: Context) -> OttyEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (OttyEntry) -> Void) {
        if context.isPreview {
            completion(.sample)
        } else {
            completion(.make(at: Date(), entries: OttySharedStore.loadEntries(), context: OttySharedStore.loadContext()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OttyEntry>) -> Void) {
        let now = Date()
        let entries = OttySharedStore.loadEntries()
        let shared = OttySharedStore.loadContext()
        let cal = Calendar.current

        // Redraw now, when the undo button should disappear, and at every midnight for the next week,
        // so "a day for N days" and the new week's reset happen without opening Otty.
        var dates: [Date] = [now]
        if let last = entries.max(by: { $0.date < $1.date }) {
            let undoEnds = last.date.addingTimeInterval(OttySharedStore.undoWindow + 1)
            if undoEnds > now { dates.append(undoEnds) }
        }
        var midnight = cal.startOfDay(for: now)
        for _ in 0..<8 {
            midnight = cal.date(byAdding: .day, value: 1, to: midnight)!
            dates.append(midnight)
        }
        let timeline = dates.sorted().map { OttyEntry.make(at: $0, entries: entries, context: shared) }
        completion(Timeline(entries: timeline, policy: .atEnd))
    }
}

// MARK: - Widgets

struct WeekSpendingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OttyWeekSpending", provider: OttyProvider()) { entry in
            WeekWidgetView(entry: entry)
        }
        .configurationDisplayName("This week")
        .description("What's left of your weekly spending, and one tap to log a purchase.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PlanStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OttyPlanStatus", provider: OttyProvider()) { entry in
            PlanWidgetView(entry: entry)
        }
        .configurationDisplayName("Your plan")
        .description("How your retirement plan is doing, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
