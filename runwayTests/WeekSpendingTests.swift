import XCTest
@testable import runway

final class WeekSpendingTests: XCTestCase {
    /// Monday-first calendar, so the test doesn't depend on the machine's region.
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testWeeklyTargetSpreadsTheMonthOverTheYear() {
        XCTAssertEqual(WeekSummary.weeklyTarget(monthly: 1_300), 300, accuracy: 0.001)
    }

    func testOnlyThisWeeksEntriesCount() {
        // Wed 16 Dec 2026; the week runs Mon 14 – Sun 20.
        let entries = [
            SpendEntry(date: date(13), amount: 99),   // Sunday before: last week
            SpendEntry(date: date(14, 9), amount: 40),
            SpendEntry(date: date(16, 8), amount: 20),
            SpendEntry(date: date(21), amount: 77),   // next Monday
        ]
        let week = WeekSummary.make(entries: entries, monthlyDayToDay: 1_300, now: date(16, 15), calendar: cal)
        XCTAssertEqual(week.spent, 60, accuracy: 0.001)
        XCTAssertEqual(week.left, 240, accuracy: 0.001)
        XCTAssertEqual(week.todayIndex, 2)
        XCTAssertEqual(week.daysLeft, 5)                 // Wed, Thu, Fri, Sat, Sun
        XCTAssertEqual(week.perDayLeft, 48, accuracy: 0.001)
        XCTAssertEqual(week.dailySpent[0], 40, accuracy: 0.001)
        XCTAssertEqual(week.dailySpent[2], 20, accuracy: 0.001)
        XCTAssertFalse(week.isOver)
    }

    func testOverTheTarget() {
        let entries = [SpendEntry(date: date(15), amount: 350)]
        let week = WeekSummary.make(entries: entries, monthlyDayToDay: 1_300, now: date(17), calendar: cal)
        XCTAssertTrue(week.isOver)
        XCTAssertEqual(week.overBy, 50, accuracy: 0.001)
        XCTAssertEqual(week.perDayLeft, 0)
        XCTAssertEqual(week.fractionSpent, 1)
    }

    func testMonthTotalFeedsTheCheckIn() {
        let entries = [
            SpendEntry(date: date(1), amount: 10),
            SpendEntry(date: date(31, 20), amount: 15),
            SpendEntry(date: cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 10))!, amount: 99),
        ]
        XCTAssertEqual(WeekSummary.total(entries: entries, monthKey: "2026-12", calendar: cal), 25, accuracy: 0.001)
    }
}
