import Foundation

// Shared by the Otty app and the Otty widget (this folder is part of both targets).
//
// Two small files live in the App Group container, so the app and the widget see the same data:
//  - spending-log.json: what the person logged ("+ €20"). Both the app and the widget write it.
//  - widget-context.json: the weekly target, currency and plan status. Only the app writes it.

nonisolated enum OttyAppGroup {
    static let identifier = "group.com.benjamingrohe.runway"

    /// The shared folder, or the app's own Application Support folder if the App Group
    /// isn't available (e.g. a build signed without it), so nothing crashes.
    static var folder: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        let fallback = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Runway", isDirectory: true)
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }
}

// MARK: - What was logged

nonisolated struct SpendEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var amount: Double
}

// MARK: - What the widget needs from the plan

nonisolated struct OttyPlanSnapshot: Codable, Equatable {
    enum Tone: String, Codable { case good, watch, bad }
    var tone: Tone
    /// "On track · target 62"
    var label: String
    /// "You can stop at 62"
    var headline: String
    /// "Left at 85"
    var leftAtEndLabel: String?
    /// "€412k"
    var leftAtEndValue: String?
}

nonisolated struct OttyWidgetContext: Codable, Equatable {
    /// Day-to-day ("everything else") spending per month, from the plan.
    var monthlyDayToDay: Double = 0
    var currencyCode: String = "USD"
    var plan: OttyPlanSnapshot? = nil
    var hasCompletedSetup: Bool = false
}

// MARK: - Store

nonisolated enum OttySharedStore {
    private static var logURL: URL { OttyAppGroup.folder.appendingPathComponent("spending-log.json") }
    private static var contextURL: URL { OttyAppGroup.folder.appendingPathComponent("widget-context.json") }

    /// How long a tap can still be undone from the widget.
    static let undoWindow: TimeInterval = 15 * 60

    static func loadEntries() -> [SpendEntry] {
        guard let data = try? Data(contentsOf: logURL) else { return [] }
        return (try? JSONDecoder().decode([SpendEntry].self, from: data)) ?? []
    }

    static func saveEntries(_ entries: [SpendEntry]) {
        // Keep about a year and a bit: enough for every check-in, small enough to stay fast.
        let cutoff = Date().addingTimeInterval(-400 * 24 * 3600)
        let kept = entries.filter { $0.date >= cutoff }.sorted { $0.date < $1.date }
        if let data = try? JSONEncoder().encode(kept) {
            try? data.write(to: logURL, options: .atomic)
        }
    }

    @discardableResult
    static func addEntry(amount: Double, date: Date = Date()) -> SpendEntry? {
        guard amount > 0 else { return nil }
        let entry = SpendEntry(date: date, amount: amount)
        var entries = loadEntries()
        entries.append(entry)
        saveEntries(entries)
        return entry
    }

    static func deleteEntry(id: UUID) {
        saveEntries(loadEntries().filter { $0.id != id })
    }

    /// Removes the newest entry if it was logged within the undo window.
    static func undoLast(now: Date = Date()) {
        var entries = loadEntries()
        guard let last = entries.max(by: { $0.date < $1.date }),
              now.timeIntervalSince(last.date) <= undoWindow else { return }
        entries.removeAll { $0.id == last.id }
        saveEntries(entries)
    }

    static func loadContext() -> OttyWidgetContext {
        guard let data = try? Data(contentsOf: contextURL) else { return OttyWidgetContext() }
        return (try? JSONDecoder().decode(OttyWidgetContext.self, from: data)) ?? OttyWidgetContext()
    }

    static func saveContext(_ context: OttyWidgetContext) {
        if let data = try? JSONEncoder().encode(context) {
            try? data.write(to: contextURL, options: .atomic)
        }
    }
}

// MARK: - This week, worked out

nonisolated struct WeekSummary: Equatable {
    let weekStart: Date
    /// Start of next week (exclusive).
    let weekEnd: Date
    let target: Double
    let spent: Double
    /// Days left in the week, today included (1–7).
    let daysLeft: Int
    /// Spending per day of the week, in calendar order (first weekday first).
    let dailySpent: [Double]
    /// Index of today in dailySpent.
    let todayIndex: Int
    /// "M T W T F S S", in the same order as dailySpent.
    let weekdayLetters: [String]

    var left: Double { target - spent }
    var isOver: Bool { spent > target + 0.5 }
    var overBy: Double { max(spent - target, 0) }
    /// What's left, spread over the days left (0 when over).
    var perDayLeft: Double { max(left, 0) / Double(max(daysLeft, 1)) }
    var fractionSpent: Double { target > 0 ? min(spent / target, 1) : 0 }
    var dailyTarget: Double { target / 7 }
    /// What they'd have spent by the end of today if spending evenly.
    var paceByToday: Double { dailyTarget * Double(todayIndex + 1) }

    /// Weekly target from a monthly amount: the month spread over the year, 52 weeks.
    static func weeklyTarget(monthly: Double) -> Double { monthly * 12 / 52 }

    static func make(
        entries: [SpendEntry],
        monthlyDayToDay: Double,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WeekSummary {
        let interval = calendar.dateInterval(of: .weekOfYear, for: now)
        let start = interval?.start ?? calendar.startOfDay(for: now)
        let end = interval?.end ?? start.addingTimeInterval(7 * 24 * 3600)

        var daily = Array(repeating: 0.0, count: 7)
        for entry in entries where entry.date >= start && entry.date < end {
            let day = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: entry.date)).day ?? 0
            daily[min(max(day, 0), 6)] += entry.amount
        }
        let today = min(max(calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0, 0), 6)

        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        let letters = (0..<7).map { symbols[(first + $0) % 7] }

        return WeekSummary(
            weekStart: start,
            weekEnd: end,
            target: weeklyTarget(monthly: monthlyDayToDay),
            spent: daily.reduce(0, +),
            daysLeft: 7 - today,
            dailySpent: daily,
            todayIndex: today,
            weekdayLetters: letters
        )
    }

    /// Total logged in one calendar month ("yyyy-MM"), for the monthly check-in.
    static func total(entries: [SpendEntry], monthKey: String, calendar: Calendar = .current) -> Double {
        let parts = monthKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return 0 }
        return entries
            .filter {
                let c = calendar.dateComponents([.year, .month], from: $0.date)
                return c.year == parts[0] && c.month == parts[1]
            }
            .reduce(0) { $0 + $1.amount }
    }
}

// MARK: - Money words

nonisolated enum OttyMoney {
    static func format(_ value: Double, code: String) -> String {
        value.formatted(.currency(code: code).precision(.fractionLength(0)))
    }

    static func symbol(code: String) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = code
        return f.currencySymbol ?? code
    }

    /// "+€20" / "+$20"
    static func plus(_ amount: Int, code: String) -> String {
        "+\(symbol(code: code))\(amount)"
    }
}
