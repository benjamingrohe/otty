import Foundation
import SwiftUI
import WidgetKit

// MARK: - Persisted snapshot

/// Everything that gets saved to disk. Deliberately excludes transient/derived state
/// like refreshTick, which has no meaning across app launches.
private struct PersistedAppState: Codable {
    var profile: FinancialProfile
    var hasCompletedOnboarding: Bool
    var monthlySpendingHistory: [MonthlySpendingRecord]
    var currentMonthActualIncome: Double
    var lastCompletedCheckInMonth: String?
    var lastDismissedCheckInMonth: String?
    var skippedCheckInMonth: String?
    var checkInStreak: Int
    var journeyStartMonth: String?
    var completedCheckInMonths: [String]
    var checkInNotificationsEnabled: Bool
    var savedScenarios: [SavedScenario]
    var projectionHistory: [ProjectionSnapshot]
    var assetHistory: [AssetHistoryEntry]
    var showPeerComparison: Bool
    var highestMilestoneCelebrated: Double

    init(
        profile: FinancialProfile,
        hasCompletedOnboarding: Bool,
        monthlySpendingHistory: [MonthlySpendingRecord],
        currentMonthActualIncome: Double,
        lastCompletedCheckInMonth: String?,
        lastDismissedCheckInMonth: String?,
        skippedCheckInMonth: String?,
        checkInStreak: Int,
        journeyStartMonth: String?,
        completedCheckInMonths: [String],
        checkInNotificationsEnabled: Bool,
        savedScenarios: [SavedScenario],
        projectionHistory: [ProjectionSnapshot],
        assetHistory: [AssetHistoryEntry],
        showPeerComparison: Bool,
        highestMilestoneCelebrated: Double
    ) {
        self.profile = profile
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.monthlySpendingHistory = monthlySpendingHistory
        self.currentMonthActualIncome = currentMonthActualIncome
        self.lastCompletedCheckInMonth = lastCompletedCheckInMonth
        self.lastDismissedCheckInMonth = lastDismissedCheckInMonth
        self.skippedCheckInMonth = skippedCheckInMonth
        self.checkInStreak = checkInStreak
        self.journeyStartMonth = journeyStartMonth
        self.completedCheckInMonths = completedCheckInMonths
        self.checkInNotificationsEnabled = checkInNotificationsEnabled
        self.savedScenarios = savedScenarios
        self.projectionHistory = projectionHistory
        self.assetHistory = assetHistory
        self.showPeerComparison = showPeerComparison
        self.highestMilestoneCelebrated = highestMilestoneCelebrated
    }

    // Explicit keys + a tolerant decoder. Every field here was added at some point after the first
    // release, and Swift's synthesized decoder throws if a non-optional key is missing — so a file
    // saved by an older build would fail to load as a whole. Only `profile` (the person's actual
    // data) stays required; every other field falls back to the same starting value the view model
    // itself uses.
    enum CodingKeys: String, CodingKey {
        case profile, hasCompletedOnboarding, monthlySpendingHistory, currentMonthActualIncome
        case lastCompletedCheckInMonth, lastDismissedCheckInMonth, skippedCheckInMonth
        case checkInStreak, journeyStartMonth, completedCheckInMonths, checkInNotificationsEnabled
        case savedScenarios, projectionHistory, assetHistory, showPeerComparison, highestMilestoneCelebrated
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decode(FinancialProfile.self, forKey: .profile)
        hasCompletedOnboarding = try c.decodeOrDefault(.hasCompletedOnboarding, default: false)
        monthlySpendingHistory = try c.decodeOrDefault(.monthlySpendingHistory, default: [])
        currentMonthActualIncome = try c.decodeOrDefault(.currentMonthActualIncome, default: 0)
        lastCompletedCheckInMonth = try c.decodeIfPresent(String.self, forKey: .lastCompletedCheckInMonth)
        lastDismissedCheckInMonth = try c.decodeIfPresent(String.self, forKey: .lastDismissedCheckInMonth)
        skippedCheckInMonth = try c.decodeIfPresent(String.self, forKey: .skippedCheckInMonth)
        checkInStreak = try c.decodeOrDefault(.checkInStreak, default: 0)
        journeyStartMonth = try c.decodeIfPresent(String.self, forKey: .journeyStartMonth)
        completedCheckInMonths = try c.decodeOrDefault(.completedCheckInMonths, default: [])
        checkInNotificationsEnabled = try c.decodeOrDefault(.checkInNotificationsEnabled, default: false)
        savedScenarios = try c.decodeOrDefault(.savedScenarios, default: [])
        projectionHistory = try c.decodeOrDefault(.projectionHistory, default: [])
        assetHistory = try c.decodeOrDefault(.assetHistory, default: [])
        showPeerComparison = try c.decodeOrDefault(.showPeerComparison, default: false)
        highestMilestoneCelebrated = try c.decodeOrDefault(.highestMilestoneCelebrated, default: 0)
    }
}

#if DEBUG
/// Debug-only: proves that saved data from OLDER builds still loads, and that current data survives a
/// save/load round trip. Runs at every debug launch and reports in the Xcode console — look for the ✅.
/// The fixture below deliberately omits every field added since the first release (hasChildren,
/// continuesAfterRetirement, mortgage fields, assetHistory, showPeerComparison, ...). If this ever
/// prints ❌, a saved file from an older build would fail to load for a real person.
private enum LegacyDecodeCheck {
    static func run() {
        var failures: [String] = []

        let legacyJSON = """
        {
          "profile": {
            "household": { "type": "Just Me", "people": [ { "name": "Me", "currentAge": 50, "lifeExpectancy": 85 } ] },
            "assets": [
              { "name": "Savings", "category": "Savings", "balance": 100000, "annualGrowthRate": 0.04 },
              { "name": "House", "category": "Real Estate", "balance": 400000, "annualGrowthRate": 0.03 }
            ],
            "incomeSources": [ { "name": "Job", "annualAmount": 90000, "startAge": 50, "endAge": 65 } ],
            "spending": { "variableMonthlySpending": 3000, "fixedExpenses": [ { "name": "Rent", "monthlyAmount": 1500 } ] },
            "goal": { "goalType": "Spend it all" }
          },
          "hasCompletedOnboarding": true,
          "monthlySpendingHistory": [],
          "currentMonthActualIncome": 0,
          "checkInStreak": 2,
          "completedCheckInMonths": ["2026-08"],
          "checkInNotificationsEnabled": true,
          "savedScenarios": [],
          "projectionHistory": []
        }
        """

        do {
            let state = try JSONDecoder().decode(PersistedAppState.self, from: Data(legacyJSON.utf8))
            if !state.hasCompletedOnboarding { failures.append("hasCompletedOnboarding lost") }
            if state.checkInStreak != 2 { failures.append("checkInStreak lost") }
            if state.profile.household.hasChildren { failures.append("hasChildren default wrong") }
            if state.profile.incomeSources.first?.continuesAfterRetirement != false { failures.append("continuesAfterRetirement default wrong") }
            if state.profile.incomeSources.first?.endAge != 65 { failures.append("income endAge lost") }
            if state.profile.assets.count != 2 { failures.append("assets lost") }
            if state.profile.assets.last?.mortgageBalance != 0 { failures.append("mortgageBalance default wrong") }
            if state.profile.spending.fixedExpenses.first?.inflatesOverTime != true { failures.append("inflatesOverTime default wrong") }
            if state.profile.spending.fixedExpenses.first?.name != "Rent" { failures.append("fixed expense lost") }
            if state.showPeerComparison { failures.append("showPeerComparison default wrong") }
            if !state.assetHistory.isEmpty { failures.append("assetHistory default wrong") }
            if state.profile.goal.retirementIntent != nil { failures.append("old file should read as never asked (retirementIntent nil)") }
        } catch {
            failures.append("old-format file failed to decode: \(error)")
        }

        // Round trip: current-format data with non-default values must come back unchanged.
        var profile = FinancialProfile()
        profile.household.hasChildren = true
        profile.goal.retirementIntent = .atAge
        profile.goal.targetRetirementAge = 62
        profile.assets = [Asset(name: "House", category: .realEstate, balance: 500_000, annualGrowthRate: 0.03,
                                mortgageBalance: 120_000, mortgageYearsRemaining: 12, plannedSaleYear: 2034)]
        profile.incomeSources = [IncomeSource(name: "Rental", annualAmount: 4_800, startAge: 50, endAge: 55,
                                              continuesAfterRetirement: true)]
        do {
            let data = try JSONEncoder().encode(profile)
            let back = try JSONDecoder().decode(FinancialProfile.self, from: data)
            if !back.household.hasChildren { failures.append("round trip: hasChildren lost") }
            if back.assets.first?.mortgageBalance != 120_000 { failures.append("round trip: mortgageBalance lost") }
            if back.assets.first?.plannedSaleYear != 2034 { failures.append("round trip: plannedSaleYear lost") }
            if back.incomeSources.first?.continuesAfterRetirement != true { failures.append("round trip: continuesAfterRetirement lost") }
            if back.goal.retirementIntent != .atAge || back.goal.targetRetirementAge != 62 { failures.append("round trip: retirement target lost") }
        } catch {
            failures.append("round trip failed: \(error)")
        }

        // A value this build doesn't know (say, written by a LATER build) must read as "never asked",
        // not make the whole file undecodable.
        do {
            let futureGoal = Data(#"{"goalType":"Spend it all","retirementIntent":"someFutureOption"}"#.utf8)
            let goal = try JSONDecoder().decode(RetirementGoal.self, from: futureGoal)
            if goal.retirementIntent != nil { failures.append("unknown retirementIntent should decode as nil") }
        } catch {
            failures.append("unknown retirementIntent threw: \(error)")
        }

        if failures.isEmpty {
            print("✅ Legacy decode check passed — saved data from older builds still loads.")
        } else {
            print("❌ Legacy decode check FAILED: \(failures.joined(separator: "; "))")
        }
    }
}
#endif


// MARK: - Check-in timeline

enum CheckInStatus {
    case start      // the very first month of the journey — the wizard's data
    case completed  // a check-in was actually done during that calendar month
    case missed     // a past month that came and went without a check-in
    case pending     // the current month — still time to complete it
    case upcoming   // next month — shown greyed out, for anticipation
}

struct CheckInTimelineEntry: Identifiable {
    var id: String { monthKey }
    var monthKey: String
    var displayLabel: String
    var status: CheckInStatus
}

/// Everything Home needs that is expensive to calculate, computed together from ONE snapshot of the plan,
/// so the screen can never show a status from one version of the data next to numbers from another.
nonisolated struct HomeAnalysis {
    var status: RunwayStatus
    var retirementSummary: RetirementAgeSummary
    var summaryTip: PlanTip?
    var monthlySpendingAdjustment: Double
    /// How the plan looks at a handful of stop ages (shown on the Why screen). Includes the target, if any.
    var ladder: RetirementLadder?
    /// Which of the five plan states Home shows, with the gap and ways through when there are any.
    var planState: PlanStateSummary?
    /// Up to two saved what-ifs, each as a difference from the plan.
    var exploring: [ExploringItem] = []
}

@Observable
class ProfileViewModel {
    var profile: FinancialProfile = FinancialProfile() {
        didSet {
            if profile.country != AppCurrency.country { AppCurrency.country = profile.country }
        }
    }
    var hasCompletedOnboarding: Bool = false

    // One record per calendar month. The "current month" figure shown/edited
    // throughout the app reads and writes into this history directly, so there's a
    // single source of truth and past months are automatically preserved.
    var monthlySpendingHistory: [MonthlySpendingRecord] = []
    private var _currentMonthActualIncome: Double = 0
    var currentMonthActualIncome: Double {
        get { _currentMonthActualIncome }
        set { _currentMonthActualIncome = max(newValue, 0) }
    }

    /// Reads/writes the current month's entry in monthlySpendingHistory. Kept
    /// for any other existing usage — the check-in flow itself now uses the
    /// month-parameterized actualSpending/setActualSpending below instead,
    /// since it can target any month, not just the current one.
    var currentMonthActualSpending: Double {
        get {
            monthlySpendingHistory.first(where: { $0.monthKey == currentMonthKey() })?.amount ?? 0
        }
        set {
            setActualSpending(newValue, forMonth: currentMonthKey())
        }
    }

    /// Reads the given month's entry in monthlySpendingHistory.
    func actualSpending(forMonth month: String) -> Double {
        monthlySpendingHistory.first(where: { $0.monthKey == month })?.amount ?? 0
    }

    /// Writes the given month's entry in monthlySpendingHistory — replaces
    /// any existing entry for that month rather than duplicating, matching
    /// how recordProjectionSnapshot handles re-completing the same month.
    func setActualSpending(_ amount: Double, forMonth month: String) {
        let clamped = max(amount, 0)
        if let index = monthlySpendingHistory.firstIndex(where: { $0.monthKey == month }) {
            monthlySpendingHistory[index].amount = clamped
        } else {
            monthlySpendingHistory.append(MonthlySpendingRecord(monthKey: month, amount: clamped))
        }
    }

    /// Past months, most recent first — excludes only the actual current
    /// month (which nothing should ever target for real data now, since
    /// check-ins default to last month and onboarding does too).
    var pastProjectionHistory: [ProjectionSnapshot] {
        let current = currentMonthKey()
        return projectionHistory
            .filter { $0.monthKey != current }
            .sorted { $0.monthKey > $1.monthKey }
    }

    /// Past months, most recent first — same current-month exclusion as
    /// pastProjectionHistory, for the same reason.
    var pastMonthlySpending: [MonthlySpendingRecord] {
        let current = currentMonthKey()
        return monthlySpendingHistory
            .filter { $0.monthKey != current }
            .sorted { $0.monthKey > $1.monthKey }
    }

    // Explicit refresh signal. Bumped whenever assets or income sources change via a
    // sheet (rather than a live-bound field), to guarantee other tabs/screens redraw
    // immediately rather than waiting for their next natural refresh.
    var refreshTick: Int = 0

    func notifyDataChanged() {
        refreshTick += 1
    }

    // Transient UI signal — any view can set this to request a tab switch
    // (0 = Home, 1 = Insights, 2 = Profile), and MainTabView observes it to
    // switch tabs, then resets it to nil. Not persisted, since it has no
    // meaning across app launches.
    var pendingTabSelection: Int? = nil

    /// Set when the widget opens Otty to log spending; Home shows the sheet, then resets it.
    var pendingOpenWeek: Bool = false

    /// What was logged during the week (shared with the widget).
    let spendLog = SpendLog()

    /// The last context written for the widget, so it's only rewritten (and reloaded) when something changed.
    @ObservationIgnored private var lastWidgetContext: OttyWidgetContext?

    /// Hands the widget what it needs: the weekly target's source, the currency and the plan status.
    func syncWidget() {
        let context = OttyWidgetContext(
            monthlyDayToDay: profile.spending.variableMonthlySpending,
            currencyCode: AppCurrency.code,
            plan: homeAnalysis?.planState.map { OttyPlanSnapshot(summary: $0, goal: profile.goal) } ?? lastWidgetContext?.plan,
            hasCompletedSetup: hasCompletedOnboarding
        )
        guard context != lastWidgetContext else { return }
        lastWidgetContext = context
        OttySharedStore.saveContext(context)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Monthly Check-In

    // Month keys are "yyyy-MM" strings so comparisons are simple string equality.
    var lastCompletedCheckInMonth: String? = nil
    var lastDismissedCheckInMonth: String? = nil
    var skippedCheckInMonth: String? = nil
    var checkInStreak: Int = 0

    // Transient — resets every app launch, never persisted. Ensures the check-in
    // prompt is only evaluated once per session, not every time Home reappears
    // (e.g. switching tabs back and forth after dismissing it).
    var hasPromptedCheckInThisSession: Bool = false

    // The month the very first check-in (onboarding completion) happened — the
    // "beginning of the journey" — plus every month since that had a completed
    // check-in. Together these let us reconstruct a full timeline, not just "most
    // recent."
    var journeyStartMonth: String? = nil
    var completedCheckInMonths: [String] = []
    var checkInNotificationsEnabled: Bool = false

    // MARK: - Saved Scenarios (debug tool)

    var savedScenarios: [SavedScenario] = []

    // MARK: - Projection History

    var projectionHistory: [ProjectionSnapshot] = []

    // MARK: - Per-Asset History (for the growth-tracking check-in tip)

    var assetHistory: [AssetHistoryEntry] = []

    // MARK: - Peer Comparison (opt-in — off by default)

    var showPeerComparison: Bool = false

    // MARK: - Net Worth Milestones

    /// The highest net worth milestone ever celebrated — prevents
    /// re-celebrating the same threshold repeatedly if net worth dips and
    /// crosses it again later (market swings, etc.).
    var highestMilestoneCelebrated: Double = 0

    // Transient UI signals for the "welcome to Home" reveal moment —
    // MonthlyCheckInView sets both when finishing a check-in, and
    // OnboardingWizardView sets both when finishing onboarding for the first
    // time. HomeView consumes them to scroll to top, count the balance up
    // from homeRevealStartingBalance (0 for a first-time reveal, the
    // pre-check-in value for a regular check-in), and draw the trajectory
    // chart's line in, then resets both. Not persisted.
    var shouldAnimateHomeReveal: Bool = false
    var homeRevealStartingBalance: Double? = nil

    /// Snapshots the current financial profile under a name, so it can be restored
    /// later — including after "Restart Onboarding" wipes the active profile.
    func saveCurrentScenario(name: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let scenario = SavedScenario(
            name: trimmedName.isEmpty ? "Untitled Scenario" : trimmedName,
            profile: profile
        )
        savedScenarios.append(scenario)
        save()
    }

    /// Replaces the active profile with a saved scenario's snapshot.
    func loadScenario(_ scenario: SavedScenario) {
        profile = scenario.profile
        // It may have been saved in an earlier year.
        profile.advanceAges(to: Self.currentYear, enteredIn: Calendar.current.component(.year, from: scenario.savedDate))
        notifyDataChanged()
        save()
    }

    func deleteScenario(_ scenario: SavedScenario) {
        savedScenarios.removeAll { $0.id == scenario.id }
        save()
    }

    func currentMonthKey() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: Date())
    }

    /// The month before the current one, in the same "yyyy-MM" format —
    /// check-ins now default to targeting THIS month, not the current one.
    /// When checking in early in a new month, you're reporting on the month
    /// that just ended, not the one that just started (which you can't have
    /// full spending data for yet).
    func previousMonthKey() -> String {
        let calendar = Calendar.current
        let previousMonthDate = calendar.date(byAdding: .month, value: -1, to: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: previousMonthDate)
    }

    private func monthKeyToDate(_ key: String) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.date(from: key)
    }

    private func nextMonthKey(_ key: String) -> String {
        guard let date = monthKeyToDate(key), let next = Calendar.current.date(byAdding: .month, value: 1, to: date) else {
            return key
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: next)
    }

    private func shortMonthLabel(_ key: String) -> String {
        guard let date = monthKeyToDate(key) else { return key }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM"
        return formatter.string(from: date)
    }

    /// Converts a "yyyy-MM" month key into a readable name, e.g. "August" or,
    /// with includeYear, "August 2026" — shared by the check-in flow and
    /// check-in history so both format month labels identically.
    func monthDisplayName(_ monthKey: String, includeYear: Bool = false) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM"
        guard let date = parser.date(from: monthKey) else { return monthKey }
        let display = DateFormatter()
        display.dateFormat = includeYear ? "MMMM yyyy" : "MMMM"
        return display.string(from: date)
    }


    private func isImmediatelyPreviousMonth(_ previous: String?, before current: String) -> Bool {
        guard let previous, let prevDate = monthKeyToDate(previous), let currDate = monthKeyToDate(current) else { return false }
        guard let expectedNext = Calendar.current.date(byAdding: .month, value: 1, to: prevDate) else { return false }
        return Calendar.current.isDate(expectedNext, equalTo: currDate, toGranularity: .month)
    }

    /// Whether the monthly check-in should be presented right now — checks
    /// whether LAST month (the check-in's actual target) has been completed,
    /// not the current month.
    var shouldShowCheckIn: Bool {
        guard hasOutstandingPreviousMonthCheckIn else { return false }
        if skippedCheckInMonth == previousMonthKey() { return false }
        return true
    }

    /// True if this is (at least) the second time we're showing the check-in for
    /// last month — i.e. the person already dismissed it once. Used to decide
    /// whether to offer the "Skip for this month" option.
    var isSecondCheckInPrompt: Bool {
        lastDismissedCheckInMonth == previousMonthKey()
    }

    func recordCheckInDismissed() {
        lastDismissedCheckInMonth = previousMonthKey()
        save()
    }

    func recordCheckInSkipped() {
        skippedCheckInMonth = previousMonthKey()
        save()
    }

    /// True when last month hasn't been checked in for yet — drives the
    /// prominent "Check in now for last month" CTA in check-in history.
    var hasOutstandingPreviousMonthCheckIn: Bool {
        guard let start = journeyStartMonth, previousMonthKey() >= start else { return false }
        return !completedCheckInMonths.contains(previousMonthKey())
    }

    /// Records a completed check-in for the given month — defaults to LAST
    /// month, since that's what a check-in normally reports on. Pass an
    /// explicit month when re-completing (updating) an older, already-past
    /// entry via "Update Info" in check-in history.
    func recordCheckInCompleted(forMonth month: String? = nil) {
        let month = month ?? previousMonthKey()

        if journeyStartMonth == nil || month < journeyStartMonth! {
            journeyStartMonth = month
        }
        if !completedCheckInMonths.contains(month) {
            completedCheckInMonths.append(month)
        }

        // Only advance the streak / lastCompletedCheckInMonth when this is
        // the newest month being recorded — re-editing an OLDER month (via
        // "Update Info" on a past entry) shouldn't rewind these, since a
        // more recent month may already be on record.
        if lastCompletedCheckInMonth == nil || month >= lastCompletedCheckInMonth! {
            if month != lastCompletedCheckInMonth {
                if isImmediatelyPreviousMonth(lastCompletedCheckInMonth, before: month) {
                    checkInStreak += 1
                } else {
                    checkInStreak = 1
                }
                lastCompletedCheckInMonth = month
            }
        }
        lastDismissedCheckInMonth = nil
        recordProjectionSnapshot(forMonth: month)
        recordAssetHistorySnapshot(forMonth: month)
        save()
    }

    /// Deletes a specific month's check-in entirely — projection snapshot,
    /// spending record, and asset history — and recomputes derived state
    /// (lastCompletedCheckInMonth, journeyStartMonth, streak) so nothing is
    /// left pointing at a now-deleted month. Used to clean up a mistaken
    /// entry (e.g. a check-in that landed on the wrong month) from check-in
    /// history.
    func deleteCheckIn(forMonth month: String) {
        projectionHistory.removeAll { $0.monthKey == month }
        monthlySpendingHistory.removeAll { $0.monthKey == month }
        assetHistory.removeAll { $0.monthKey == month }
        completedCheckInMonths.removeAll { $0 == month }

        if lastCompletedCheckInMonth == month {
            lastCompletedCheckInMonth = completedCheckInMonths.max()
        }
        if journeyStartMonth == month {
            journeyStartMonth = completedCheckInMonths.min()
        }
        recomputeCheckInStreak()
        save()
    }

    /// Recomputes checkInStreak from scratch based on completedCheckInMonths
    /// — the current streak is the length of the consecutive run ending at
    /// the most recent completed month. Deleting an entry can shorten or
    /// break this run in ways a simple decrement can't safely capture, so
    /// this recomputes it fresh rather than trying to patch the counter.
    private func recomputeCheckInStreak() {
        let sorted = completedCheckInMonths.sorted()
        guard !sorted.isEmpty else {
            checkInStreak = 0
            return
        }
        var streak = 1
        var index = sorted.count - 1
        while index > 0 {
            if isImmediatelyPreviousMonth(sorted[index - 1], before: sorted[index]) {
                streak += 1
                index -= 1
            } else {
                break
            }
        }
        checkInStreak = streak
    }

    /// Logs every asset's current (post-delta) balance under this month —
    /// replacing any existing entry for that asset+month, matching how
    /// recordProjectionSnapshot handles re-completing the same month.
    private func recordAssetHistorySnapshot(forMonth month: String) {
        for asset in profile.assets {
            assetHistory.removeAll { $0.assetID == asset.id && $0.monthKey == month }
            assetHistory.append(AssetHistoryEntry(assetID: asset.id, monthKey: month, balance: asset.balance))
        }
    }

    /// Captures the current plan's outlook under the given month, replacing any
    /// existing snapshot for that month (so re-completing a check-in for the same
    /// month updates rather than duplicates).
    private func recordProjectionSnapshot(forMonth month: String) {
        let snapshot = ProjectionSnapshot(
            monthKey: month,
            status: result.status,
            projectedEndingBalance: result.endingBalance,
            yearsUntilMoneyRunsOut: result.yearsUntilMoneyRunsOut,
            firstShortfallYear: result.firstShortfallYear,
            totalAssetValue: profile.totalEquity
        )
        projectionHistory.removeAll { $0.monthKey == month }
        projectionHistory.append(snapshot)
    }

    // MARK: - Debug: test history injection

    /// "yyyy-MM" for N months before the real current month — used only by the
    /// debug tools below, never by the real check-in flow.
    private func monthKey(monthsAgo: Int) -> String {
        let targetDate = Calendar.current.date(byAdding: .month, value: -monthsAgo, to: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: targetDate)
    }

    /// DEBUG TOOL: writes one specific past month's worth of spending record,
    /// projection snapshot, and per-asset history — without going through the
    /// real check-in flow or changing the system clock. For precisely testing
    /// a specific over/under-spending amount. monthsAgo must be at least 1 —
    /// this never touches the actual current month.
    func injectTestMonth(monthsAgo: Int, spendAmount: Double) {
        guard monthsAgo >= 1 else { return }
        let month = monthKey(monthsAgo: monthsAgo)

        monthlySpendingHistory.removeAll { $0.monthKey == month }
        monthlySpendingHistory.append(MonthlySpendingRecord(monthKey: month, amount: spendAmount))

        let snapshot = ProjectionSnapshot(
            monthKey: month,
            status: result.status,
            projectedEndingBalance: result.endingBalance,
            yearsUntilMoneyRunsOut: result.yearsUntilMoneyRunsOut,
            firstShortfallYear: result.firstShortfallYear,
            totalAssetValue: profile.totalEquity
        )
        projectionHistory.removeAll { $0.monthKey == month }
        projectionHistory.append(snapshot)

        for asset in profile.assets {
            assetHistory.removeAll { $0.assetID == asset.id && $0.monthKey == month }
            assetHistory.append(AssetHistoryEntry(assetID: asset.id, monthKey: month, balance: asset.balance))
        }

        registerDebugMonthInTimeline(month)
        save()
    }

    /// DEBUG TOOL: one-tap generation of many months of VARIED test history —
    /// randomized spend (some over budget, some under) and slightly jittered
    /// balances per month. Specifically for exercising MonthlyHistoryCard's
    /// year-collapsing (needs real volume to look meaningful) and
    /// AssetGrowthCheckCard (needs 6+ months per asset).
    func generateTestHistory(monthCount: Int = 14) {
        let baseBudget = monthlyBudget
        let baseTotal = profile.totalEquity

        for i in stride(from: monthCount, through: 1, by: -1) {
            let month = monthKey(monthsAgo: i)
            let spend = baseBudget * Double.random(in: 0.75...1.3)

            monthlySpendingHistory.removeAll { $0.monthKey == month }
            monthlySpendingHistory.append(MonthlySpendingRecord(monthKey: month, amount: spend))

            let totalForMonth = baseTotal * Double.random(in: 0.92...1.05)
            let snapshot = ProjectionSnapshot(
                monthKey: month,
                status: result.status,
                projectedEndingBalance: result.endingBalance,
                yearsUntilMoneyRunsOut: result.yearsUntilMoneyRunsOut,
                firstShortfallYear: result.firstShortfallYear,
                totalAssetValue: totalForMonth
            )
            projectionHistory.removeAll { $0.monthKey == month }
            projectionHistory.append(snapshot)

            for asset in profile.assets {
                assetHistory.removeAll { $0.assetID == asset.id && $0.monthKey == month }
                assetHistory.append(AssetHistoryEntry(assetID: asset.id, monthKey: month, balance: asset.balance * Double.random(in: 0.9...1.08)))
            }

            registerDebugMonthInTimeline(month)
        }

        save()
    }

    /// Marks a debug-injected month as "completed" in the check-in timeline,
    /// and pushes journeyStartMonth back if this month predates it — without
    /// this, Check-In Journey has no idea these fake months exist, since it's
    /// driven by completedCheckInMonths/journeyStartMonth specifically, not by
    /// the presence of spending/projection/asset history.
    private func registerDebugMonthInTimeline(_ month: String) {
        if !completedCheckInMonths.contains(month) {
            completedCheckInMonths.append(month)
        }
        if journeyStartMonth == nil || month < journeyStartMonth! {
            journeyStartMonth = month
        }
    }

    /// DEBUG TOOL: wipes all spending/projection/asset history for a clean
    /// slate while testing — does NOT touch the profile itself (assets,
    /// income, spending settings stay as-is).
    func clearAllTestHistory() {
        monthlySpendingHistory.removeAll()
        projectionHistory.removeAll()
        assetHistory.removeAll()
        completedCheckInMonths.removeAll()
        checkInStreak = 0
        journeyStartMonth = nil
        lastCompletedCheckInMonth = nil
        highestMilestoneCelebrated = 0
        save()
    }

    /// Every month from the start of the journey through today, marked completed or
    /// missed, plus one extra "upcoming" tile for next month.
    /// Total distinct months ever checked in.
    var totalMonthsCheckedIn: Int {
        completedCheckInMonths.count
    }

    /// The longest run of CONSECUTIVE completed months ever achieved — not the
    /// same as the current streak, which resets if a month is missed. This is
    /// a permanent high-water mark, used for milestone badges.
    var longestCheckInStreak: Int {
        guard !completedCheckInMonths.isEmpty else { return 0 }
        let sorted = completedCheckInMonths.sorted()
        var longest = 1
        var current = 1
        for i in 1..<sorted.count {
            if isImmediatelyPreviousMonth(sorted[i - 1], before: sorted[i]) {
                current += 1
                longest = max(longest, current)
            } else {
                current = 1
            }
        }
        return longest
    }

    var checkInTimeline: [CheckInTimelineEntry] {
        guard let start = journeyStartMonth else { return [] }
        let current = currentMonthKey()

        var months: [String] = []
        var cursor = start
        while true {
            months.append(cursor)
            if cursor == current { break }
            cursor = nextMonthKey(cursor)
            if months.count > 600 { break } // safety guard against any date-logic edge case
        }

        // Which CALENDAR months actually had a check-in recorded during
        // them — based on when it was recorded (date), not which month's
        // data it represents (monthKey). A check-in done in September that
        // reports on August's spending should mark SEPTEMBER completed
        // here, since that's the month the person actually showed up and
        // did it — the timeline tracks check-in consistency, not which
        // month each snapshot's data belongs to.
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM"
        let recordedMonths = Set(projectionHistory.map { dateFormatter.string(from: $0.date) })

        var entries: [CheckInTimelineEntry] = months.map { month in
            let status: CheckInStatus
            if month == start {
                status = .start
            } else if recordedMonths.contains(month) {
                status = .completed
            } else if month == current {
                status = .pending
            } else {
                status = .missed
            }
            return CheckInTimelineEntry(monthKey: month, displayLabel: shortMonthLabel(month), status: status)
        }

        let upcoming = nextMonthKey(current)
        entries.append(CheckInTimelineEntry(monthKey: upcoming, displayLabel: shortMonthLabel(upcoming), status: .upcoming))

        return entries
    }

    // MARK: - Cached projections
    //
    // The projection is a pure function of the profile (and the current year), but it used to be
    // recomputed on EVERY read of `result` — Home alone reads it five times per render, on top of the
    // retirement-age solver, the plan tip and the spending-room solver, all on the main thread.
    // Everything below is keyed on a fingerprint of the profile, so each answer is calculated once
    // per change to the data instead of once per read.

    /// Changes whenever anything that affects the projection changes: any edit to the profile, or the
    /// calendar year rolling over. Reading `profile` here also registers the dependency, so a view
    /// that uses the fingerprint re-evaluates when the profile is edited.
    var profileFingerprint: Int {
        var hasher = Hasher()
        if let data = try? Self.fingerprintEncoder.encode(profile) {
            // Byte by byte: Data's own hashing only looks at the first 80 bytes and the length, so
            // changing a balance from 520,000 to 250,000 would go unnoticed.
            data.withUnsafeBytes { hasher.combine(bytes: $0) }
        }
        hasher.combine(Calendar.current.component(.year, from: Date()))
        return hasher.finalize()
    }

    private static let fingerprintEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    /// The plan Home describes (see `PlanStateCalculator.plan`) and its projection.
    private struct CurrentPlan {
        var profile: FinancialProfile
        var result: ProjectionResult
    }

    @ObservationIgnored private var cachedPlan: (fingerprint: Int, value: CurrentPlan)?

    private var currentPlan: CurrentPlan {
        let fingerprint = profileFingerprint
        if let cached = cachedPlan, cached.fingerprint == fingerprint {
            return cached.value
        }
        #if DEBUG
        print("Projection recalculated (cache miss) — expect this once per change to your data, not per screen draw.")
        #endif
        // The earliest age is only needed (and only solved for) when they want to stop as soon as they can.
        let needsEarliest = profile.goal.retirementIntent == .asSoonAsPossible
        let earliest = needsEarliest ? ProjectionEngine.solveEarliestRetirementAge(for: profile) : nil
        let planProfile = PlanStateCalculator.plan(for: profile, earliestAge: earliest).profile
        let fresh = CurrentPlan(profile: planProfile, result: ProjectionEngine.project(profile: planProfile))
        cachedPlan = (fingerprint, fresh)
        return fresh
    }

    /// The profile with work ending when the plan says it does (the target age, for someone who has
    /// one). Use it with `result`, and as the starting point of any what-if. For showing or editing
    /// what the person entered, use `profile`.
    var planProfile: FinancialProfile { currentPlan.profile }

    /// The projection of the plan Home describes, so every chart and total agrees with Home. Cheap to
    /// read as often as a view likes: it is only recalculated when the profile (or the year) has
    /// actually changed.
    var result: ProjectionResult { currentPlan.result }

    /// The expensive extras on Home (retirement-age solver, plan tip, spending-room solver),
    /// calculated off the main thread. nil only until the first calculation finishes; after that it
    /// always holds the most recent FINISHED analysis, so Home keeps showing it while a newer one is
    /// computing instead of flickering.
    var homeAnalysis: HomeAnalysis?

    @ObservationIgnored private var homeAnalysisFingerprint: Int?
    @ObservationIgnored private var homeAnalysisInFlight: Int?
    @ObservationIgnored private var homeAnalysisTask: Task<Void, Never>?

    /// Puts a chosen gap bridge into the real plan: the home sale or the early 401(k) draw becomes
    /// part of the profile, so Home simply shows on track afterwards.
    func applyBridge(_ kind: Bridge.Kind) {
        func sell(_ id: UUID, _ year: Int) {
            if let i = profile.assets.firstIndex(where: { $0.id == id }) { profile.assets[i].plannedSaleYear = year }
        }
        func drawEarly(_ id: UUID, _ year: Int) {
            if let i = profile.assets.firstIndex(where: { $0.id == id }) { profile.assets[i].plannedEarlyAccessYear = year }
        }
        switch kind {
        case .sellHome(let id, let year): sell(id, year)
        case .early401k(let id, let year): drawEarly(id, year)
        case .both(let homeID, let k401ID, let year): sell(homeID, year); drawEarly(k401ID, year)
        }
        save()
    }

    /// The confirmation shown after a change was added to the plan in one tap (with Undo).
    /// nil when there's nothing to confirm. Not saved: it only matters right after the tap.
    var planChangeConfirmation: PlanChangeConfirmation?

    /// One tap from the gap sheet: the bridge goes straight into the plan, the plan recalculates,
    /// and Home / Plan show a confirmation with the new result and an Undo.
    func addBridgeToPlan(_ bridge: Bridge) {
        let ids: [UUID]
        switch bridge.kind {
        case .sellHome(let id, _), .early401k(let id, _): ids = [id]
        case .both(let homeID, let k401ID, _): ids = [homeID, k401ID]
        }
        let before = profile.assets
            .filter { ids.contains($0.id) }
            .map { PlanChangeConfirmation.AssetBefore(assetID: $0.id, plannedSaleYear: $0.plannedSaleYear, plannedEarlyAccessYear: $0.plannedEarlyAccessYear) }
        applyBridge(bridge.kind)
        notifyDataChanged()
        planChangeConfirmation = PlanChangeConfirmation(title: bridge.title, fingerprint: profileFingerprint, before: before)
        scheduleHomeAnalysisRefresh(delayMilliseconds: 0)
    }

    /// Puts the plan back the way it was before the last one-tap change.
    func undoPlanChange() {
        guard let change = planChangeConfirmation else { return }
        for old in change.before {
            if let i = profile.assets.firstIndex(where: { $0.id == old.assetID }) {
                profile.assets[i].plannedSaleYear = old.plannedSaleYear
                profile.assets[i].plannedEarlyAccessYear = old.plannedEarlyAccessYear
            }
        }
        planChangeConfirmation = nil
        save()
        notifyDataChanged()
        scheduleHomeAnalysisRefresh(delayMilliseconds: 0)
    }

    /// True when the Home analysis was calculated from the profile as it is right now.
    var isHomeAnalysisCurrent: Bool {
        homeAnalysis != nil && homeAnalysisFingerprint == profileFingerprint
    }

    @MainActor
    func refreshHomeAnalysis() async {
        let fingerprint = profileFingerprint
        if homeAnalysis != nil, homeAnalysisFingerprint == fingerprint { return }   // already current
        if homeAnalysisInFlight == fingerprint { return }                           // already being computed
        homeAnalysisInFlight = fingerprint
        defer { if homeAnalysisInFlight == fingerprint { homeAnalysisInFlight = nil } }

        let profileSnapshot = profile
        let year = Calendar.current.component(.year, from: Date())

        #if DEBUG
        let started = CFAbsoluteTimeGetCurrent()
        #endif

        let (analysis, plan) = await Task.detached(priority: .userInitiated) {
            let asEntered = ProjectionEngine.project(profile: profileSnapshot)
            let summary = RetirementAgeCalculator.summarize(profile: profileSnapshot, result: asEntered, currentYear: year)
            let planProfile = PlanStateCalculator.plan(for: profileSnapshot, earliestAge: summary.retirementAge).profile
            let planResult = ProjectionEngine.project(profile: planProfile)
            var isGreen = false
            if case .green = planResult.status { isGreen = true }
            let plan = PlanStateCalculator.summarize(profile: profileSnapshot, currentYear: year, earliestAge: summary.retirementAge)
            let analysis = HomeAnalysis(
                status: planResult.status,
                retirementSummary: summary,
                summaryTip: PlanTipsEngine.summaryTip(profile: planProfile, result: planResult, currentYear: year),
                // Only ever shown for a fully on-track plan, so don't pay for the solver otherwise.
                monthlySpendingAdjustment: isGreen
                    ? ProjectionEngine.solveMonthlySpendingAdjustment(for: planProfile)
                    : 0,
                ladder: RetirementLadderCalculator.build(
                    profile: profileSnapshot,
                    earliestAge: summary.retirementAge,
                    targetAge: profileSnapshot.goal.statedTargetAge
                ),
                planState: plan,
                exploring: ExploringCalculator.summarize(
                    profile: planProfile,
                    endAge: plan.endAge
                )
            )
            return (analysis, CurrentPlan(profile: planProfile, result: planResult))
        }.value

        #if DEBUG
        print(String(format: "Home analysis finished in %.0f ms (off the main thread).", (CFAbsoluteTimeGetCurrent() - started) * 1000))
        #endif

        // If the data changed while this was computing, a newer calculation is responsible for
        // publishing. Discarding this one is what keeps stale numbers from ever being shown as current.
        guard fingerprint == profileFingerprint else { return }
        cachedPlan = (fingerprint, plan)
        homeAnalysis = analysis
        homeAnalysisFingerprint = fingerprint
        syncWidget()
    }

    /// Warms the analysis in the background — after a short pause, so a burst of edits triggers one
    /// calculation rather than one per edit. Called after every save, so by the time someone gets back
    /// to Home the answer is usually already there.
    func scheduleHomeAnalysisRefresh(delayMilliseconds: Int = 400) {
        guard hasCompletedOnboarding else { return }
        homeAnalysisTask?.cancel()
        homeAnalysisTask = Task { @MainActor [weak self] in
            if delayMilliseconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delayMilliseconds) * 1_000_000)
            }
            guard !Task.isCancelled, let self else { return }
            await self.refreshHomeAnalysis()
        }
    }

    var projectedEndingBalance: Double {
        result.endingBalance
    }

    var monthlyBudget: Double {
        profile.currentMonthlyFixedCosts + profile.spending.variableMonthlySpending
    }

    /// Sum of currently-active fixed expenses this month, at today's rates (no
    /// inflation projection). Lets the monthly check-in ask only for variable
    /// spending, computing the full total automatically.
    var currentMonthlyFixedTotal: Double { profile.currentMonthlyFixedCosts }

    // MARK: - Persistence

    /// The folder everything is saved in. Tests pass their own.
    private let storageDirectory: URL

    private static var defaultStorageDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Runway", isDirectory: true)
    }

    private var stateFileURL: URL { storageDirectory.appendingPathComponent("state.json") }

    /// A simple, rotating backup of the last known-good save, written just
    /// before each new save — a cheap safety net independent of load()'s
    /// own protections, in case a future issue ever slips past those too.
    private var stateBackupURL: URL { storageDirectory.appendingPathComponent("state.backup.json") }

    /// True when a saved state file exists on disk but failed to load —
    /// the file itself couldn't be read, or its contents didn't decode.
    /// This is fundamentally different from "no file exists yet" (a
    /// genuine fresh install) and the UI should treat it as such: show a
    /// clear, honest message rather than silently presenting onboarding as
    /// if the person had never used the app. See save()'s own guard below
    /// for why this flag matters even more than the message it enables.
    ///
    /// Only `load()` and `startOverKeepingDamagedFile()` change this. Closing the message on screen must
    /// not: that used to lift the guard, and the next save replaced the person's data with an empty plan.
    private(set) var loadFailedWithCorruptData: Bool = false

    /// What to tell the person after a saved plan couldn't be read. nil once they've seen it.
    enum LoadProblem {
        /// The last save was damaged; the one before it was fine and is in use now.
        case restoredFromBackup
        /// Neither could be read. Nothing is saved until they choose what to do.
        case unreadable
    }
    var loadProblem: LoadProblem?

    init(storageDirectory: URL? = nil) {
        self.storageDirectory = storageDirectory ?? Self.defaultStorageDirectory
        try? FileManager.default.createDirectory(at: self.storageDirectory, withIntermediateDirectories: true)
        #if DEBUG
        LegacyDecodeCheck.run()
        Task.detached(priority: .utility) { RetirementScanCheck.run() }
        #endif
        load()
        syncWidget()
        scheduleHomeAnalysisRefresh(delayMilliseconds: 0)
    }

    func save() {
        // Never overwrite a file that failed to load. If load() couldn't
        // decode the saved state, every in-memory property here is just
        // sitting at its empty default — writing that out now would
        // permanently destroy the person's actual data, which up to this
        // point is still fully intact, untouched, on disk. This guard is
        // the single most important line in this file.
        guard !loadFailedWithCorruptData else {
            print("Skipping save — a previous load failure is unresolved; refusing to risk overwriting saved data.")
            return
        }

        // A plan being saved for the first time gets the year its ages belong to.
        if profile.household.agesAsOfYear == nil { profile.advanceAges(to: Self.currentYear) }

        // Keep one rotating backup of whatever was last saved, made right
        // before writing the new version — a recovery point that costs
        // almost nothing and doesn't depend on this guard being sufficient
        // on its own.
        if FileManager.default.fileExists(atPath: stateFileURL.path) {
            try? FileManager.default.removeItem(at: stateBackupURL)
            try? FileManager.default.copyItem(at: stateFileURL, to: stateBackupURL)
        }

        let state = PersistedAppState(
            profile: profile,
            hasCompletedOnboarding: hasCompletedOnboarding,
            monthlySpendingHistory: monthlySpendingHistory,
            currentMonthActualIncome: currentMonthActualIncome,
            lastCompletedCheckInMonth: lastCompletedCheckInMonth,
            lastDismissedCheckInMonth: lastDismissedCheckInMonth,
            skippedCheckInMonth: skippedCheckInMonth,
            checkInStreak: checkInStreak,
            journeyStartMonth: journeyStartMonth,
            completedCheckInMonths: completedCheckInMonths,
            checkInNotificationsEnabled: checkInNotificationsEnabled,
            savedScenarios: savedScenarios,
            projectionHistory: projectionHistory,
            assetHistory: assetHistory,
            showPeerComparison: showPeerComparison,
            highestMilestoneCelebrated: highestMilestoneCelebrated
        )
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: stateFileURL, options: .atomic)
        } catch {
            print("Failed to save Runway state: \(error)")
        }
        scheduleHomeAnalysisRefresh()
        syncWidget()
    }

    func load() {
        // No file at all is a genuine, ordinary fresh install — nothing
        // wrong here, just proceed with the empty defaults every property
        // already has.
        guard FileManager.default.fileExists(atPath: stateFileURL.path) else { return }

        do {
            apply(try readState(at: stateFileURL), savedIn: savedYear(of: stateFileURL))
        } catch let error as DecodingError {
            // A file exists but its contents are damaged — this is NOT a fresh install, and must
            // never be treated like one. The save before it is usually fine, so use that.
            print("Failed to load Runway state — a saved file exists but could not be decoded: \(error)")
            // The damaged file is moved aside first, so that saving again can't copy it over the
            // good backup. If that isn't possible, nothing is touched and saving stays blocked.
            if let backup = try? readState(at: stateBackupURL), setAside(stateFileURL) {
                apply(backup, savedIn: savedYear(of: stateBackupURL))
                try? FileManager.default.copyItem(at: stateBackupURL, to: stateFileURL)
                loadProblem = .restoredFromBackup
            } else {
                loadFailedWithCorruptData = true
                loadProblem = .unreadable
            }
        } catch {
            // The file couldn't be opened at all (the phone is locked, say). It may be perfectly
            // fine, so don't replace it with anything; save() stays blocked.
            print("Failed to read Runway state: \(error)")
            loadFailedWithCorruptData = true
            loadProblem = .unreadable
        }
    }

    /// For a plan that can't be read: lets the person set up again, without deleting anything. The
    /// unreadable files stay on the device under another name, so they can still be recovered.
    func startOverKeepingDamagedFile() {
        guard loadFailedWithCorruptData, setAside(stateFileURL) else { return }
        if FileManager.default.fileExists(atPath: stateBackupURL.path) { _ = setAside(stateBackupURL) }
        loadFailedWithCorruptData = false
        loadProblem = nil
    }

    private func readState(at url: URL) throws -> PersistedAppState {
        try JSONDecoder().decode(PersistedAppState.self, from: Data(contentsOf: url))
    }

    /// Renames a damaged file, e.g. "state.damaged-20261222-101500.json". Returns whether it worked.
    private func setAside(_ url: URL) -> Bool {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = url.deletingPathExtension().lastPathComponent + ".damaged-\(formatter.string(from: Date())).json"
        do {
            try FileManager.default.moveItem(at: url, to: storageDirectory.appendingPathComponent(name))
            return true
        } catch {
            print("Couldn't set a damaged file aside: \(error)")
            return false
        }
    }

    private func apply(_ state: PersistedAppState, savedIn year: Int?) {
        profile = state.profile
        hasCompletedOnboarding = state.hasCompletedOnboarding
        monthlySpendingHistory = state.monthlySpendingHistory
        currentMonthActualIncome = state.currentMonthActualIncome
        lastCompletedCheckInMonth = state.lastCompletedCheckInMonth
        lastDismissedCheckInMonth = state.lastDismissedCheckInMonth
        skippedCheckInMonth = state.skippedCheckInMonth
        checkInStreak = state.checkInStreak
        journeyStartMonth = state.journeyStartMonth
        completedCheckInMonths = state.completedCheckInMonths
        checkInNotificationsEnabled = state.checkInNotificationsEnabled
        savedScenarios = state.savedScenarios
        projectionHistory = state.projectionHistory
        assetHistory = state.assetHistory
        showPeerComparison = state.showPeerComparison
        highestMilestoneCelebrated = state.highestMilestoneCelebrated
        advanceAgesIfNeeded(savedIn: year)
    }

    // MARK: - A new year

    static var currentYear: Int { Calendar.current.component(.year, from: Date()) }

    /// The year a file was last written: which year the ages in it belong to, for a plan saved
    /// before Otty kept track of that.
    private func savedYear(of url: URL) -> Int? {
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        return modified.map { Calendar.current.component(.year, from: $0) }
    }

    /// Everyone in the plan gets a year older on January 1. Called when a plan is loaded and whenever
    /// the app comes back to the front, so it also works if the app stayed open over New Year.
    func advanceAgesIfNeeded(savedIn savedYear: Int? = nil, currentYear: Int = ProfileViewModel.currentYear) {
        guard !loadFailedWithCorruptData, profile.advanceAges(to: currentYear, enteredIn: savedYear) else { return }
        notifyDataChanged()
        save()
    }

    /// Debug tool: wipes all data and restarts onboarding from scratch — for
    /// testing the app's setup flow repeatedly without reinstalling.
    func resetForDebugging() {
        profile = FinancialProfile()
        hasCompletedOnboarding = false
        monthlySpendingHistory = []
        currentMonthActualIncome = 0
        lastCompletedCheckInMonth = nil
        lastDismissedCheckInMonth = nil
        skippedCheckInMonth = nil
        checkInStreak = 0
        journeyStartMonth = nil
        completedCheckInMonths = []
        hasPromptedCheckInThisSession = false
        checkInNotificationsEnabled = false
        projectionHistory = []
        assetHistory = []
        NotificationManager.shared.cancelMonthlyReminder()
        save()
        notifyDataChanged()
    }
}
