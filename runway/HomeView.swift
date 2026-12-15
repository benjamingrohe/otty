import SwiftUI

struct HomeView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var showingCheckIn = false
    @State private var showingTimingSheet = false
    @State private var showingPlanDetail = false

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var planEndYear: Int {
        currentYear + viewModel.profile.household.totalPlanYears
    }

    // Combines the status-gated plan summary tip with the spending-pattern
    // tip (which isn't status-gated) — the pattern tip goes first since a
    // consistent over/under-spending drift is often the single most
    // actionable thing to flag, ahead of longer-term plan trouble. The
    // detailed, option-by-option fixes (real estate timing, 401(k) access,
    // spending cuts) no longer show here at all — they live in the
    // dedicated "Address the Gap" Insights section instead.
    private var combinedTips: [PlanTip] {
        var tips: [PlanTip] = []
        if let patternTip = PlanTipsEngine.spendingPatternTip(
            spendingHistory: viewModel.pastMonthlySpending,
            monthlyBudget: viewModel.monthlyBudget
        ) {
            tips.append(patternTip)
        }
        // Calculated off the main thread together with the status card (see
        // ProfileViewModel.homeAnalysis) — absent for the first moment after launch, then it appears.
        // The plan-state card now explains the problem itself, so the summary tip only shows
        // when there's no state yet.
        if viewModel.homeAnalysis?.planState == nil, let summaryTip = viewModel.homeAnalysis?.summaryTip {
            tips.append(summaryTip)
        }
        return tips
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    /// Scrolls to top and lets ProjectedBalanceCard/TrajectoryChartView pick
    /// up their own count-up/draw-in animations (both computed from
    /// shouldAnimateHomeReveal + homeRevealStartingBalance). Guards on the
    /// live value rather than assuming it's only ever called once, so it's
    /// safe to call from both onAppear and onChange without double-firing.
    private func handleHomeRevealIfNeeded(scrollProxy: ScrollViewProxy) {
        guard viewModel.shouldAnimateHomeReveal else { return }
        withAnimation {
            scrollProxy.scrollTo("homeTop", anchor: .top)
        }
        // Reset AFTER giving ProjectedBalanceCard/TrajectoryChartView a
        // moment to read the signal — clearing it too early would cancel
        // their animations before they start.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            viewModel.shouldAnimateHomeReveal = false
            viewModel.homeRevealStartingBalance = nil
        }
    }

    var body: some View {
        let _ = viewModel.refreshTick // ensures this view redraws whenever assets/income change
        NavigationStack {
            ZStack {
                OttyBackgroundView()

                ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: 24) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(greeting).ottyEyebrow()
                                Text("Your plan")
                                    .font(OttyTheme.headline(30))
                                    .foregroundStyle(OttyTheme.textPrimary)
                            }
                            Spacer()
                            Circle()
                                .fill(OttyTheme.cardBackground)
                                .frame(width: 44, height: 44)
                                .overlay(
                                    Image("OttyMascot")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 34, height: 34)
                                )
                                .clipShape(Circle())
                                .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
                        }
                        .padding(.top, 8)
                        .id("homeTop")

                        // The status AND its numbers come from one snapshot (homeAnalysis), so the
                        // card is always internally consistent even while a newer calculation runs.
                        if let plan = viewModel.homeAnalysis?.planState {
                            // One card, five states: it answers their goal first, or says plainly why not.
                            PlanStateCard(
                                summary: plan,
                                goal: viewModel.profile.goal,
                                onOpenDetail: { showingPlanDetail = true },
                                onChangeTarget: { showingTimingSheet = true }
                            )
                        } else if let analysis = viewModel.homeAnalysis {
                            PremiumStatusCard(
                                status: analysis.status,
                                summary: analysis.retirementSummary,
                                goal: viewModel.profile.goal,
                                viewModel: viewModel,
                                animateFrom: viewModel.shouldAnimateHomeReveal ? viewModel.homeRevealStartingBalance : nil
                            )
                        } else {
                            StatusCardPlaceholder()
                        }


                        // "Not sure yet": how the plan looks across ages. Tapping one sets it as the target.
                        if viewModel.profile.goal.retirementIntent == .notSure,
                           let ladder = viewModel.homeAnalysis?.ladder {
                            AgeLadderCard(ladder: ladder, showGapNote: viewModel.homeAnalysis?.planState?.gap == nil) { age in
                                viewModel.profile.goal.retirementIntent = .atAge
                                viewModel.profile.goal.targetRetirementAge = age
                                viewModel.save()
                            }
                        }

                        // Anyone not working toward a specific age can still set one, any time.
                        if viewModel.homeAnalysis != nil,
                           viewModel.profile.goal.retirementIntent != nil,
                           viewModel.profile.goal.statedTargetAge == nil {
                            Button { showingTimingSheet = true } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "target")
                                        .font(.system(size: 13))
                                    Text("Have an age in mind? Set a target")
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(OttyTheme.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                            }
                            .buttonStyle(.plain)
                        }

                        // Asked once, for people who set up Otty before this question existed.
                        if viewModel.profile.goal.retirementIntent == nil {
                            RetirementTimingPromptCard(
                                onAnswer: { showingTimingSheet = true },
                                onDismiss: {
                                    viewModel.profile.goal.retirementIntent = .notSure
                                    viewModel.save()
                                }
                            )
                        }

                        HomeInsightsCarousel(
                            tips: combinedTips,
                            profile: viewModel.profile,
                            assetHistory: viewModel.assetHistory,
                            showPeerComparison: viewModel.showPeerComparison,
                            onEnablePeerComparison: { viewModel.showPeerComparison = true; viewModel.save() },
                            onAddressGap: { viewModel.pendingTabSelection = 1 }
                        )

                        TrajectoryCard(result: viewModel.result, currentYear: currentYear, profile: viewModel.profile, viewModel: viewModel)

                        // Showing "extra spending room" is misleading for any
                        // plan that isn't fully on track — it implies slack
                        // that doesn't actually exist when there's an
                        // upcoming gap or worse to address instead.
                        if let analysis = viewModel.homeAnalysis, analysis.status == .green {
                            SpendingRoomCard(
                                monthlyAdjustment: analysis.monthlySpendingAdjustment,
                                currentFlexibleMonthlySpending: viewModel.profile.spending.variableMonthlySpending,
                                fixedCostsThisMonth: viewModel.currentMonthlyFixedTotal
                            )
                        }

                        if let lastMonth = viewModel.pastMonthlySpending.first {
                            LastMonthSpendingRecapCard(
                                lastMonth: lastMonth,
                                monthlyBudget: viewModel.monthlyBudget,
                                fixedCostsLastMonth: viewModel.currentMonthlyFixedTotal
                            )
                        }

                        CheckInTimelineCard(
                            entries: viewModel.checkInTimeline,
                            streak: viewModel.checkInStreak,
                            longestStreak: viewModel.longestCheckInStreak,
                            totalMonthsCheckedIn: viewModel.totalMonthsCheckedIn,
                            viewModel: viewModel
                        )

                        MonthlyHistoryCard(
                            spendingRecords: viewModel.pastMonthlySpending,
                            projectionSnapshots: viewModel.pastProjectionHistory,
                            monthlyBudget: viewModel.monthlyBudget,
                            viewModel: viewModel
                        )
                    }
                    .padding()
                }
                .onAppear {
                    // Covers the onboarding case: HomeView doesn't exist yet
                    // when the wizard sets shouldAnimateHomeReveal, so it
                    // mounts with the flag already true rather than
                    // transitioning to true while already observing —
                    // onChange alone would never fire for that.
                    handleHomeRevealIfNeeded(scrollProxy: scrollProxy)
                }
                .onChange(of: viewModel.shouldAnimateHomeReveal) { _, justCompleted in
                    // Covers the check-in case: HomeView already exists (just
                    // not the active tab), so it witnesses the actual
                    // false-to-true transition.
                    guard justCompleted else { return }
                    handleHomeRevealIfNeeded(scrollProxy: scrollProxy)
                }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // Recalculates the expensive extras off the main thread whenever the plan's data changes
            // (and the first time Home appears). Cancelled and restarted automatically on each change.
            .task(id: viewModel.profileFingerprint) {
                await viewModel.refreshHomeAnalysis()
            }
            .onAppear {
                if NotificationManager.shared.didRequestCheckInFromNotification {
                    NotificationManager.shared.didRequestCheckInFromNotification = false
                    showingCheckIn = true
                } else if !viewModel.hasPromptedCheckInThisSession && viewModel.shouldShowCheckIn {
                    viewModel.hasPromptedCheckInThisSession = true
                    showingCheckIn = true
                }
            }
            .onChange(of: NotificationManager.shared.didRequestCheckInFromNotification) { _, tapped in
                if tapped {
                    NotificationManager.shared.didRequestCheckInFromNotification = false
                    showingCheckIn = true
                }
            }
            .sheet(isPresented: $showingPlanDetail) {
                if let plan = viewModel.homeAnalysis?.planState {
                    PlanDetailSheet(summary: plan, viewModel: viewModel)
                }
            }
            .sheet(isPresented: $showingCheckIn) {
                MonthlyCheckInView(viewModel: viewModel, isPresented: $showingCheckIn, targetMonth: viewModel.previousMonthKey())
                    .interactiveDismissDisabled()
            }
            .sheet(isPresented: $showingTimingSheet, onDismiss: {
                // Opening the sheet counts as being asked — a swipe-down shouldn't ask again.
                if viewModel.profile.goal.retirementIntent == nil {
                    viewModel.profile.goal.retirementIntent = .notSure
                }
                viewModel.save()
            }) {
                RetirementTimingSheet(viewModel: viewModel) { showingTimingSheet = false }
            }
        }
    }
}

// MARK: - Check-in journey timeline

struct CheckInTimelineCard: View {
    let entries: [CheckInTimelineEntry]
    let streak: Int
    let longestStreak: Int
    let totalMonthsCheckedIn: Int
    let viewModel: ProfileViewModel

    @State private var expandedYears: Set<String> = []
    @State private var checkInTargetMonth: String? = nil

    private static let milestoneDefinitions: [(threshold: Int, label: String, icon: String)] = [
        (3, "3 Months", "star.fill"),
        (6, "6 Months", "star.circle.fill"),
        (12, "1 Year", "trophy.fill")
    ]

    private var achievedMilestones: [(threshold: Int, label: String, icon: String)] {
        Self.milestoneDefinitions.filter { longestStreak >= $0.threshold }
    }

    private var currentYearString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter.string(from: Date())
    }

    private var currentYearEntries: [CheckInTimelineEntry] {
        entries.filter { $0.monthKey.hasPrefix(currentYearString) }
    }

    private var pastYearsGrouped: [(year: String, entries: [CheckInTimelineEntry], completedCount: Int)] {
        let past = entries.filter { !$0.monthKey.hasPrefix(currentYearString) }
        let grouped = Dictionary(grouping: past) { String($0.monthKey.prefix(4)) }
        return grouped.keys.sorted(by: >).map { year in
            let yearEntries = (grouped[year] ?? []).sorted { $0.monthKey < $1.monthKey }
            let completed = yearEntries.filter { $0.status == .completed }.count
            return (year, yearEntries, completed)
        }
    }

    var body: some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Check-in journey").ottyEyebrow()

                HStack(spacing: 0) {
                    statBlock(value: "\(streak)", label: "Current streak", icon: "flame.fill", color: .orange)
                    Spacer()
                    statBlock(value: "\(longestStreak)", label: "Best streak", icon: "star.fill", color: OttyTheme.numberAccent)
                    Spacer()
                    statBlock(value: "\(totalMonthsCheckedIn)", label: "Months checked in", icon: "checkmark.seal.fill", color: OttyTheme.primary)
                }

                if !achievedMilestones.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(achievedMilestones, id: \.label) { milestone in
                            HStack(spacing: 4) {
                                Image(systemName: milestone.icon)
                                Text(milestone.label)
                            }
                            .font(.caption.bold())
                            .foregroundStyle(OttyTheme.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(OttyTheme.primary.opacity(0.12))
                            .clipShape(Capsule())
                        }
                    }
                }

                Divider()

                monthRow(currentYearEntries)

                ForEach(pastYearsGrouped, id: \.year) { group in
                    yearDisclosure(group)
                }
            }
            .ottyCard()
            .sheet(isPresented: Binding(
                get: { checkInTargetMonth != nil },
                set: { if !$0 { checkInTargetMonth = nil } }
            )) {
                if let checkInTargetMonth {
                    MonthlyCheckInView(
                        viewModel: viewModel,
                        isPresented: Binding(
                            get: { self.checkInTargetMonth != nil },
                            set: { if !$0 { self.checkInTargetMonth = nil } }
                        ),
                        targetMonth: checkInTargetMonth
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func statBlock(value: String, label: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(color)
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
            }
            Text(label)
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    private func monthRow(_ rowEntries: [CheckInTimelineEntry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(rowEntries) { entry in
                    monthCircle(entry)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private func monthCircle(_ entry: CheckInTimelineEntry) -> some View {
        let isTappable = entry.status == .pending || entry.status == .missed
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .strokeBorder(borderColor(for: entry.status), style: strokeStyle(for: entry.status))
                    .background(Circle().fill(fillColor(for: entry.status)))
                    .frame(width: 40, height: 40)
                icon(for: entry.status)
            }
            Text(entry.displayLabel)
                .font(.caption)
                .foregroundStyle(entry.status == .upcoming ? OttyTheme.textSecondary.opacity(0.6) : OttyTheme.textSecondary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard isTappable else { return }
            checkInTargetMonth = entry.monthKey
        }
    }

    private func yearDisclosure(_ group: (year: String, entries: [CheckInTimelineEntry], completedCount: Int)) -> some View {
        DisclosureGroup(
            isExpanded: Binding(
                get: { expandedYears.contains(group.year) },
                set: { isExpanded in
                    if isExpanded { expandedYears.insert(group.year) } else { expandedYears.remove(group.year) }
                }
            )
        ) {
            monthRow(group.entries)
        } label: {
            HStack {
                Text(group.year)
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
                Spacer()
                Text("\(group.completedCount)/\(group.entries.count) checked in")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }
        }
        .tint(OttyTheme.primary)
    }

    private func borderColor(for status: CheckInStatus) -> Color {
        switch status {
        case .start: return OttyTheme.numberAccent
        case .completed: return OttyTheme.primary
        case .missed: return Color.gray.opacity(0.35)
        case .pending: return .orange
        case .upcoming: return .gray.opacity(0.35)
        }
    }

    private func fillColor(for status: CheckInStatus) -> Color {
        switch status {
        case .start: return OttyTheme.numberAccent.opacity(0.12)
        case .completed: return OttyTheme.primary.opacity(0.12)
        case .missed: return Color.gray.opacity(0.05)
        case .pending: return .orange.opacity(0.1)
        case .upcoming: return .gray.opacity(0.05)
        }
    }

    private func strokeStyle(for status: CheckInStatus) -> StrokeStyle {
        status == .upcoming ? StrokeStyle(lineWidth: 2, dash: [4, 3]) : StrokeStyle(lineWidth: 2)
    }

    @ViewBuilder
    private func icon(for status: CheckInStatus) -> some View {
        switch status {
        case .start:
            Image(systemName: "flag.fill").font(.caption.bold()).foregroundStyle(OttyTheme.numberAccent)
        case .completed:
            Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(OttyTheme.primary)
        case .missed:
            // A missed month isn't a failure: show it as a quiet gap, not a red X.
            Image(systemName: "minus").font(.caption).foregroundStyle(.gray)
        case .pending:
            Image(systemName: "ellipsis").font(.caption.bold()).foregroundStyle(.orange)
        case .upcoming:
            Image(systemName: "clock").font(.caption).foregroundStyle(.gray)
        }
    }
}

// MARK: - Stoplight status card

struct PremiumStatusCard: View {
    let status: RunwayStatus
    let summary: RetirementAgeSummary
    let goal: RetirementGoal
    @Bindable var viewModel: ProfileViewModel
    /// If set (and different from the starting balance), the number counts
    /// up from this value on appear instead of just showing the final
    /// number — used right after a check-in to make the change tangible.
    var animateFrom: Double? = nil
    /// Optional explanation of what this card's numbers assume, supplied
    /// by a screen where the card sits next to content that could
    /// otherwise be mistaken for the same scenario (Life Events: this
    /// card is a "stop all work income at the earliest age" hypothetical,
    /// while the timeline below shows the actual plan). When set, it
    /// replaces the default reassurance/fallback caption and is tinted
    /// with the status color. Home passes nothing and is unchanged.
    var contextCaption: String? = nil

    @State private var displayedBalance: Double?
    @State private var tiltShine = TiltShineManager()
    @State private var isFlipped = false

    private var goalText: String {
        goal.goalType == .leaveInheritance
            ? "Leave \(goal.inheritanceAmount.formatted(.currency(code: "USD").precision(.fractionLength(0))))"
            : "Spend it all"
    }

    /// The card's own gradient tone shifts with status — deep sage when
    /// things are fine, warming through amber and rust as risk increases.
    /// Each pair deliberately widens the gap between its two stops (a
    /// noticeably lighter top-left, a similarly deep bottom-right) rather
    /// than just shifting both stops lighter together — that's what makes
    /// the diagonal sweep itself read clearly instead of nearly flat.
    private var gradientColors: [Color] {
        switch status {
        case .green:
            return [Color(red: 0.290, green: 0.478, blue: 0.408), Color(red: 0.110, green: 0.200, blue: 0.169)]
        case .yellow:
            return [Color(red: 0.549, green: 0.435, blue: 0.239), Color(red: 0.290, green: 0.200, blue: 0.090)]
        case .warning:
            return [Color(red: 0.612, green: 0.478, blue: 0.243), Color(red: 0.290, green: 0.157, blue: 0.078)]
        case .red:
            return [Color(red: 0.545, green: 0.267, blue: 0.216), Color(red: 0.239, green: 0.114, blue: 0.090)]
        }
    }

    private var statusDotColor: Color {
        switch status {
        case .green: return Color(red: 0.722, green: 0.863, blue: 0.773)
        case .yellow: return Color(red: 0.984, green: 0.812, blue: 0.494)
        case .warning: return Color(red: 0.984, green: 0.812, blue: 0.494)
        case .red: return Color(red: 0.953, green: 0.686, blue: 0.651)
        }
    }

    private var statusLabel: String {
        switch status {
        case .green: return "On track"
        case .yellow: return "At risk"
        case .warning: return "Temporary gap"
        case .red: return "Off track"
        }
    }

    /// A plain, non-grouped year string — SwiftUI's Text(_:) interpolation of an
    /// Int inside a string literal applies locale number-grouping by default
    /// (producing "2,027" instead of "2027"), which reads wrong for a year.
    private func yearString(_ year: Int) -> String {
        year.formatted(.number.grouping(.never))
    }

    var body: some View {
        ZStack {
            frontFace
                .opacity(isFlipped ? 0 : 1)
            backFace
                .opacity(isFlipped ? 1 : 0)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .onAppear {
            // Covers onboarding: this card is freshly created with
            // animateFrom already set, not transitioning to it — onChange
            // alone never witnesses that as a change.
            triggerCountUpIfNeeded()
            tiltShine.start()
        }
        .onDisappear {
            // Stop device-motion updates once the card isn't visible —
            // this is a small, ongoing battery cost, so it shouldn't run
            // any longer than the card is actually on screen.
            tiltShine.stop()
        }
        .onChange(of: animateFrom) { _, _ in
            // Covers check-in: the card already existed, so it genuinely
            // witnesses the value changing.
            triggerCountUpIfNeeded()
        }
    }

    // MARK: - Front

    @ViewBuilder
    private var frontFace: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 8, height: 8)
                    Text(statusLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Text("Goal: \(goalText)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                Button {
                    withAnimation(.easeInOut(duration: 0.5)) { isFlipped = true }
                } label: {
                    Text("i")
                        .font(.system(size: 12, weight: .medium, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 20, height: 20)
                        .overlay(
                            Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1.5)
                        )
                }
                .padding(.leading, 8)
            }

            if summary.retirementAge == nil, summary.runOutAge == nil, let gapAge = summary.gapStartAge {
                // The plan doesn't run out for good, but money is short somewhere along the way —
                // and no retirement age closes that gap on its own. Say so rather than naming an age.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your plan has a gap starting at age")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Text(String(gapAge))
                        .font(.system(size: 44, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                }
                Text("Money is short for a stretch, then recovers — and no retirement age closes that gap on its own.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                if let contextCaption {
                    contextCaptionView(contextCaption)
                } else {
                    Text("See \"What you can do\" in Insights for ways to bridge it.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
            } else if summary.retirementAge == nil {
                // No viable retirement age was found even working through
                // life expectancy — falls back to the plan's actual,
                // as-entered run-out point rather than forcing an age onto
                // a situation where none exists.
                let runOutAge = summary.runOutAge ?? summary.currentAge
                let runOutYear = summary.runOutCalendarYear ?? summary.retirementCalendarYear
                let yearsShort = summary.yearsShortOfGoal ?? 0
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your current plan runs out at age")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Text(String(runOutAge))
                        .font(.system(size: 44, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                }
                Text("\(yearString(runOutYear)) — \(yearsShort) year\(yearsShort == 1 ? "" : "s") before your goal of \(summary.lifeExpectancyAge).")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                if let contextCaption {
                    contextCaptionView(contextCaption)
                } else {
                    Text("Retiring today isn't supported by your current plan.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
            } else if summary.canRetireToday {
                // The best possible outcome — no age number needed at all,
                // just the direct statement.
                Text("You could retire today.")
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Your assets and income already support your goal, starting now.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                balanceStatsRow
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You can retire at age")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Text(String(summary.retirementAge ?? summary.currentAge))
                        .font(.system(size: 44, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                }
                Text("That's in \(summary.yearsUntilRetirement) year\(summary.yearsUntilRetirement == 1 ? "" : "s") — \(yearString(summary.retirementCalendarYear)).")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                balanceStatsRow
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                // A soft, off-center highlight simulating light catching one
                // corner of a metal card. Its resting position is
                // (0.85, -0.1); tilting the device shifts it via
                // TiltShineManager, using real device attitude. In the
                // Simulator (no gyroscope) or with Reduce Motion on, the
                // manager never starts, so this just stays at its static
                // resting position — expected, not broken.
                RadialGradient(
                    colors: [.white.opacity(0.22), .white.opacity(0)],
                    center: highlightCenter,
                    startRadius: 0,
                    endRadius: 280
                )
                .animation(.easeOut(duration: 0.15), value: highlightCenter)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// The two-stat row (starting balance at retirement, balance at life
    /// expectancy) plus the reassurance caption — shared by both the
    /// normal age-hero layout and the "retire today" special case, since
    /// both have real figures worth showing underneath.
    @ViewBuilder
    private var balanceStatsRow: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Starting balance (age \(summary.retirementAge ?? summary.currentAge))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(displayedBalance ?? summary.startingBalanceAtRetirement, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("At age \(summary.lifeExpectancyAge)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(summary.balanceAtLifeExpectancy, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
            }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(.white.opacity(0.15)).frame(height: 1)
        }
        if let contextCaption {
            contextCaptionView(contextCaption)
                .padding(.top, 2)
        } else {
            Text("Covers your planned spending through \(summary.lifeExpectancyAge) — with room to spare, or a cushion if you need it.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.top, 2)
        }
    }

    /// The caption supplied via contextCaption, tinted with the card's
    /// own status color so it reads as part of the card's message rather
    /// than fine print. fixedSize lets it wrap to as many lines as the
    /// explanation needs instead of truncating.
    private func contextCaptionView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(statusDotColor)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Back (info)

    @ViewBuilder
    private var backFace: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Why an age, not a number?")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.173, green: 0.173, blue: 0.165))
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.5)) { isFlipped = false }
                } label: {
                    Text("×")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color(red: 0.173, green: 0.173, blue: 0.165))
                        .frame(width: 20, height: 20)
                        .overlay(
                            Circle().strokeBorder(Color(red: 0.173, green: 0.173, blue: 0.165).opacity(0.35), lineWidth: 1.5)
                        )
                }
            }
            Text("Most retirement tools ask \u{201C}what number do you need?\u{201D} — but a dollar target is hard to actually feel.")
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 0.239, green: 0.239, blue: 0.227))
            Text("This age is your plan's honest answer to \u{201C}when could I stop?\u{201D} — the earliest point your savings, income, and spending hold up through your goal, accounting for timing a single number can't. It moves as your real situation does.")
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 0.239, green: 0.239, blue: 0.227))
            #if DEBUG
            if !summary.testYearByYear.isEmpty {
                NavigationLink {
                    DebugProjectionView(viewModel: viewModel, overrideYearByYear: summary.testYearByYear, overrideTitle: "Retire at \(summary.retirementAge.map(String.init) ?? "?") — Test")
                } label: {
                    Text("Debug: inspect retirement-age test (year-by-year)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(red: 0.239, green: 0.239, blue: 0.227).opacity(0.7))
                }
            }
            #endif
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(red: 0.894, green: 0.894, blue: 0.882), Color(red: 0.722, green: 0.722, blue: 0.702)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// The highlight's resting position (0.85, -0.1), shifted by the
    /// current tilt offsets within a modest range — visible movement
    /// without the highlight leaving the card's vicinity entirely.
    private var highlightCenter: UnitPoint {
        let baseX = 0.85
        let baseY = -0.1
        let shiftRange = 0.55
        return UnitPoint(
            x: baseX + tiltShine.xOffset * shiftRange,
            y: baseY + tiltShine.yOffset * shiftRange
        )
    }

    private func triggerCountUpIfNeeded() {
        guard let animateFrom, abs(animateFrom - summary.startingBalanceAtRetirement) > 1, displayedBalance == nil || displayedBalance == summary.startingBalanceAtRetirement else { return }
        displayedBalance = animateFrom
        withAnimation(.easeOut(duration: 1.2)) {
            displayedBalance = summary.startingBalanceAtRetirement
        }
    }
}

// MARK: - Spending headroom / shortfall card

struct SpendingRoomCard: View {
    let monthlyAdjustment: Double // positive = headroom, negative = shortfall
    let currentFlexibleMonthlySpending: Double
    let fixedCostsThisMonth: Double

    private var isOnTarget: Bool { abs(monthlyAdjustment) < 10 }
    private var isHeadroom: Bool { monthlyAdjustment >= 0 }
    private var badgeColor: Color { isOnTarget ? OttyTheme.primary : (isHeadroom ? OttyTheme.primary : OttyTheme.warning) }
    private var daysInCurrentMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: Date())?.count ?? 30
    }
    private var dailyBaseline: Double {
        currentFlexibleMonthlySpending / Double(daysInCurrentMonth)
    }
    private var projectedTotal: Double {
        currentFlexibleMonthlySpending + fixedCostsThisMonth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This month's variable spending plan").ottyEyebrow()

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(currentFlexibleMonthlySpending, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text("/mo")
                    .font(.subheadline)
                    .foregroundStyle(OttyTheme.textSecondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("≈")
                    .font(.subheadline)
                    .foregroundStyle(OttyTheme.textSecondary)
                Text(dailyBaseline, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.system(size: 17, weight: .semibold, design: .serif))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("/day")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }

            // Mirrors the "Total: X · Budget: Y" line on Last Month's card
            // (and the check-in flow's own wording) — same phrasing in all
            // three places so the connection between them is immediate.
            Text("Total: \(projectedTotal, format: .currency(code: "USD").precision(.fractionLength(0)))/mo (projected)")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)

            // A real visual badge for the adjustment, not plain text — this is
            // now the secondary figure, so it needs its own distinct treatment
            // to still read clearly at a glance.
            HStack(spacing: 6) {
                Image(systemName: isOnTarget ? "checkmark.circle.fill" : (isHeadroom ? "arrow.up.circle.fill" : "arrow.down.circle.fill"))
                Text(isOnTarget
                     ? "Right on target"
                     : "\(isHeadroom ? "+" : "-")\(abs(monthlyAdjustment), format: .currency(code: "USD").precision(.fractionLength(0)))/mo \(isHeadroom ? "extra room" : "cut needed")")
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(badgeColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(badgeColor.opacity(0.12)))
            .overlay(Capsule().strokeBorder(badgeColor.opacity(0.35), lineWidth: 1))

            Text(isOnTarget
                 ? "Your current spending lines up closely with your goal."
                 : (isHeadroom
                    ? "You could spend this much more per month and still meet your goal."
                    : "You'd need to cut spending by this much per month to meet your goal."))
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}

// MARK: - Asset allocation analysis

/// Shows how assets break down across categories, plus a stock-exposure
/// comparison against the common "110 minus age" guideline. Important
/// limitation, stated explicitly in the UI: only the Stocks/Brokerage
/// category can be confidently classified as equities — a 401(k)/IRA could
/// internally be anything from all-stock to conservative bond-heavy, and we
/// have no visibility into that, so it's excluded from the stock percentage
/// rather than guessed at.
struct AssetAllocationCard: View {
    let profile: FinancialProfile

    private var currentAge: Int {
        profile.household.simulationStartAge
    }

    /// Equity-adjusted, not raw balance — profile.totalAssets sums raw balance,
    /// which for real estate is gross market value before the mortgage. That
    /// mismatches what the projection engine actually treats as net worth
    /// (equity), so this recomputes it correctly here.
    private func equityValue(for asset: Asset) -> Double {
        asset.category == .realEstate ? max(asset.balance - asset.mortgageBalance, 0) : asset.balance
    }

    private var totalAssets: Double {
        profile.totalEquity
    }

    private var categoryBreakdown: [(category: AssetCategory, amount: Double, percent: Double)] {
        let total = totalAssets
        guard total > 0 else { return [] }
        let grouped = Dictionary(grouping: profile.assets, by: \.category)
        return AssetCategory.allCases.compactMap { category -> (AssetCategory, Double, Double)? in
            guard let assets = grouped[category], !assets.isEmpty else { return nil }
            let amount = assets.reduce(0) { $0 + equityValue(for: $1) }
            return (category, amount, amount / total)
        }.sorted { $0.1 > $1.1 }
    }

    // Confirmed floor — only what's actually in Stocks/Brokerage.
    private var stockPercent: Double {
        let total = totalAssets
        guard total > 0 else { return 0 }
        let stockAmount = profile.assets.filter { $0.category == .stocks }.reduce(0) { $0 + $1.balance }
        return stockAmount / total * 100
    }

    // Best-case ceiling — Stocks/Brokerage PLUS the entire 401(k)/IRA balance,
    // as if it were 100% equities. A 401(k) could genuinely be anywhere from
    // all-stock to conservative bond-heavy, and we have no visibility into
    // which — this ceiling exists specifically so we never falsely claim
    // someone is under-exposed to stocks when their unseen 401(k) allocation
    // could easily close that gap on its own.
    private var maxPossibleStockPercent: Double {
        let total = totalAssets
        guard total > 0 else { return 0 }
        let stockAmount = profile.assets.filter { $0.category == .stocks }.reduce(0) { $0 + $1.balance }
        let retirementAmount = profile.assets.filter { $0.category == .retirement401k }.reduce(0) { $0 + $1.balance }
        return (stockAmount + retirementAmount) / total * 100
    }

    private var retirementPercent: Double {
        let total = totalAssets
        guard total > 0 else { return 0 }
        let retirementAmount = profile.assets.filter { $0.category == .retirement401k }.reduce(0) { $0 + $1.balance }
        return retirementAmount / total * 100
    }

    private var recommendedStockPercent: Double {
        Double(max(min(110 - currentAge, 100), 0))
    }

    private var stockGapDescription: String? {
        let threshold = 15.0
        // Robust claim: even counting ONLY confirmed Stocks/Brokerage, already
        // notably above the guideline. True regardless of what's inside the
        // 401(k).
        if stockPercent - recommendedStockPercent > threshold {
            return "Stocks/Brokerage (\(Int(stockPercent))%) runs above the \"110 minus age\" guideline (\(Int(recommendedStockPercent))%) — more growth potential, more volatility."
        }
        // Robust claim: even in the BEST case (counting the entire 401(k) as
        // if it were 100% stock), still notably below the guideline.
        if recommendedStockPercent - maxPossibleStockPercent > threshold {
            return "Stocks/Brokerage (\(Int(stockPercent))%) runs below the \"110 minus age\" guideline (\(Int(recommendedStockPercent))%) — more stability, less growth potential."
        }
        // The guideline falls somewhere inside the confirmed-to-best-case
        // range — we genuinely can't say which side of it you're on without
        // knowing your 401(k)'s actual composition, so we say that plainly
        // rather than force a guess in either direction.
        if retirementPercent > 15 {
            return "Confirmed Stocks/Brokerage: \(Int(stockPercent))%. With \(Int(retirementPercent))% in 401(k)/IRA (mix unknown), true exposure could reach \(Int(maxPossibleStockPercent))% vs. a \(Int(recommendedStockPercent))% guideline."
        }
        return nil
    }

    var body: some View {
        if !categoryBreakdown.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Asset allocation").ottyEyebrow()

                GeometryReader { geo in
                    HStack(spacing: 1.5) {
                        ForEach(categoryBreakdown, id: \.category) { item in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(item.category.trajectoryColor)
                                .frame(width: max(geo.size.width * item.percent, 3))
                        }
                    }
                }
                .frame(height: 14)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(categoryBreakdown, id: \.category) { item in
                        HStack {
                            Circle()
                                .fill(item.category.trajectoryColor)
                                .frame(width: 8, height: 8)
                            Text(item.category.rawValue)
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Text("\(Int((item.percent * 100).rounded()))%")
                                .font(.caption.bold())
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                    }
                }

                if let stockGapDescription {
                    Divider()
                    Text(stockGapDescription)
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()
                Text("Rule of thumb: hold about (110 minus your age)% in stocks — \(Int(recommendedStockPercent))% at age \(currentAge). Only reflects Stocks/Brokerage; other holdings may include their own mix. Not financial advice.")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ottyCard()
        }
    }
}


/// Surfaces the gap between last month's actual spending and the plan's
/// budget, and — importantly — makes explicit that entering a spending
/// figure at check-in only records it historically; it does NOT update the
/// forward-looking variableMonthlySpending baseline the projection is built
/// on. Without this, someone could overspend for months while the plan
/// silently keeps assuming the original budget.
struct LastMonthSpendingRecapCard: View {
    let lastMonth: MonthlySpendingRecord
    let monthlyBudget: Double
    let fixedCostsLastMonth: Double

    // The badge/diff intentionally stays TOTAL vs TOTAL — that's the only
    // apples-to-apples comparison; variable-only spending against a total
    // budget wouldn't mean anything.
    private var diff: Double { lastMonth.amount - monthlyBudget }
    private var isOver: Bool { diff > 1 }
    private var isUnder: Bool { diff < -1 }
    private var badgeColor: Color { isOver ? OttyTheme.warning : OttyTheme.primary }
    private var variablePortion: Double { max(lastMonth.amount - fixedCostsLastMonth, 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Last month's variable spending").ottyEyebrow()

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(variablePortion, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .font(.system(size: 26, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text("in \(lastMonth.displayLabel)")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }

            // Same phrasing as the check-in flow's own "Total: X · Budget: Y"
            // line and This Month's card — consistent wording across all
            // three so the connection between them is immediate.
            Text("Total: \(lastMonth.amount, format: .currency(code: "USD").precision(.fractionLength(0))) · Budget: \(monthlyBudget, format: .currency(code: "USD").precision(.fractionLength(0)))/mo")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)

            if isOver || isUnder {
                HStack(spacing: 6) {
                    Image(systemName: isOver ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                    Text("\(abs(diff), format: .currency(code: "USD").precision(.fractionLength(0))) \(isOver ? "over" : "under") your \(monthlyBudget, format: .currency(code: "USD").precision(.fractionLength(0)))/mo budget")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(badgeColor.opacity(0.12))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(badgeColor.opacity(0.35), lineWidth: 1))

                Text(isOver
                     ? "If this becomes your new normal rather than a one-off, your plan won't reflect it until you update your Variable Spending baseline in the Spending screen."
                     : "Nice cushion. If this becomes typical, you may have more room in your plan than it currently assumes.")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            } else {
                Text("Right on target with your plan's budget.")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}


// MARK: - Past spending history (collapsible tiles per month)

/// One month's combined spending + balance data, merged from two separate
/// sources (MonthlySpendingRecord has no balance field; ProjectionSnapshot has
/// no... well, it has everything, but predates spending tracking in some old
/// data) — both are reliably keyed by the same monthKey at check-in time, so
/// merging is safe, but either side can be missing for a given month.
private struct MonthHistoryEntry: Identifiable {
    var id: String { monthKey }
    let monthKey: String
    let spending: Double?
    let balance: Double?

    var displayLabel: String {
        let inFormatter = DateFormatter()
        inFormatter.dateFormat = "yyyy-MM"
        guard let date = inFormatter.date(from: monthKey) else { return monthKey }
        let outFormatter = DateFormatter()
        outFormatter.dateFormat = "MMMM yyyy"
        return outFormatter.string(from: date)
    }

    var year: String { String(monthKey.prefix(4)) }
}

private func mergedHistory(spending: [MonthlySpendingRecord], balances: [ProjectionSnapshot]) -> [MonthHistoryEntry] {
    var byMonth: [String: (spending: Double?, balance: Double?)] = [:]
    for record in spending {
        byMonth[record.monthKey, default: (nil, nil)].spending = record.amount
    }
    for snapshot in balances {
        byMonth[snapshot.monthKey, default: (nil, nil)].balance = snapshot.totalAssetValue
    }
    return byMonth
        .map { MonthHistoryEntry(monthKey: $0.key, spending: $0.value.spending, balance: $0.value.balance) }
        .sorted { $0.monthKey > $1.monthKey }
}

/// Monthly spending + balance history. The last 6 months show individually;
/// anything older collapses into one row per year (avg monthly spending,
/// year-end balance), expanding on tap — keeps this scaling to years of use
/// without the default view growing past a handful of rows.
struct MonthlyHistoryCard: View {
    let spendingRecords: [MonthlySpendingRecord]
    let projectionSnapshots: [ProjectionSnapshot]
    let monthlyBudget: Double
    let viewModel: ProfileViewModel

    @State private var expandedYears: Set<String> = []

    private var entries: [MonthHistoryEntry] {
        mergedHistory(spending: spendingRecords, balances: projectionSnapshots)
    }

    private var currentYearString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter.string(from: Date())
    }

    // All months within the current calendar year, shown individually — not
    // capped at 6, so the current year never gets prematurely folded into a
    // collapsed group. Only PRIOR years collapse.
    private var recentEntries: [MonthHistoryEntry] {
        entries.filter { $0.year == currentYearString }
    }

    private var olderEntriesByYear: [(year: String, entries: [MonthHistoryEntry])] {
        let older = entries.filter { $0.year != currentYearString }
        let grouped = Dictionary(grouping: older, by: \.year)
        return grouped.keys.sorted(by: >).map { year in
            (year: year, entries: (grouped[year] ?? []).sorted { $0.monthKey > $1.monthKey })
        }
    }

    // Vanity metric — average monthly spending across all tracked months,
    // once there's enough data (6+) for it to mean anything.
    private var averageMonthlySpending: (value: Double, monthCount: Int)? {
        let spendingValues = entries.compactMap(\.spending)
        guard spendingValues.count >= 6 else { return nil }
        return (spendingValues.reduce(0, +) / Double(spendingValues.count), spendingValues.count)
    }

    var body: some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Monthly history")
                    .ottyEyebrow()
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                if let average = averageMonthlySpending {
                    Text("Avg \(average.value, format: .currency(code: "USD").precision(.fractionLength(0)))/mo across \(average.monthCount) months")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                }

                ForEach(recentEntries) { entry in
                    monthRow(entry)
                    if entry.id != recentEntries.last?.id || !olderEntriesByYear.isEmpty {
                        Divider().padding(.horizontal, 16)
                    }
                }

                ForEach(olderEntriesByYear, id: \.year) { group in
                    yearRow(group.year, group.entries)
                    if group.year != olderEntriesByYear.last?.year {
                        Divider().padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 4)
            }
            .background(OttyTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.05), radius: 14, x: 0, y: 6)
        }
    }

    @ViewBuilder
    private func monthRow(_ entry: MonthHistoryEntry) -> some View {
        HStack(alignment: .top) {
            Text(entry.displayLabel)
                .font(.subheadline.bold())
                .foregroundStyle(OttyTheme.textPrimary)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let spending = entry.spending {
                    let diff = spending - monthlyBudget
                    Text("\(spending, format: .currency(code: "USD").precision(.fractionLength(0))) spent")
                        .font(.caption)
                        .foregroundStyle(diff <= 0 ? OttyTheme.primary : OttyTheme.warning)
                }
                if let balance = entry.balance {
                    Text("\(balance, format: .currency(code: "USD").precision(.fractionLength(0))) balance")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                if entry.spending == nil && entry.balance == nil {
                    Text("No data")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func yearRow(_ year: String, _ yearEntries: [MonthHistoryEntry]) -> some View {
        let spendingValues = yearEntries.compactMap(\.spending)
        let avgSpending = spendingValues.isEmpty ? nil : spendingValues.reduce(0, +) / Double(spendingValues.count)
        // yearEntries is sorted most-recent-first, so the first entry with a
        // balance is that year's most recent (year-end, from our perspective).
        let yearEndBalance = yearEntries.first(where: { $0.balance != nil })?.balance

        DisclosureGroup(
            isExpanded: Binding(
                get: { expandedYears.contains(year) },
                set: { isExpanded in
                    if isExpanded { expandedYears.insert(year) } else { expandedYears.remove(year) }
                }
            )
        ) {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink {
                    YearInReviewView(year: year, viewModel: viewModel)
                } label: {
                    HStack {
                        Label("View \(year) in Review", systemImage: "sparkles")
                            .font(.subheadline.bold())
                            .foregroundStyle(OttyTheme.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                    .padding(.vertical, 8)
                }
                Divider().padding(.horizontal, 16)
                ForEach(yearEntries) { entry in
                    monthRow(entry)
                    if entry.id != yearEntries.last?.id {
                        Divider().padding(.horizontal, 16)
                    }
                }
            }
        } label: {
            HStack {
                Text(year)
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if let avgSpending {
                        Text("Avg \(avgSpending, format: .currency(code: "USD").precision(.fractionLength(0)))/mo")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    if let yearEndBalance {
                        Text("Ended at \(yearEndBalance, format: .currency(code: "USD").precision(.fractionLength(0)))")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
        }
        .tint(OttyTheme.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}


// MARK: - Placeholder while the first calculation finishes

/// Same footprint as the status card, shown only for the moment between launch and the first
/// finished calculation — the analysis is warmed in the background after every save, so this is
/// rarely visible at all.
private struct StatusCardPlaceholder: View {
    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("Calculating your plan…")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .background(OttyTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
