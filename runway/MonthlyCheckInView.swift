import SwiftUI
import UIKit
import StoreKit

enum CheckInStep {
    case intro, spending, assets, celebration
}

struct MonthlyCheckInView: View {
    @Bindable var viewModel: ProfileViewModel
    @Binding var isPresented: Bool
    /// Which month this check-in session records data for — normally last
    /// month (the default check-in target), but can be any past month when
    /// re-completing an older entry via "Update Info" in check-in history.
    let targetMonth: String

    @State private var step: CheckInStep = .intro
    @State private var goingForward = true
    @State private var displayedBalance: Double = 0
    @State private var oldProjectedBalance: Double = 0
    @State private var oldNetWorth: Double = 0
    @State private var showDelta = false
    @State private var showStatusPop = false
    @Environment(\.requestReview) private var requestReview
    @State private var showMilestone = false
    @State private var celebratedMilestone: Double? = nil
    @State private var isReCompletingThisMonth = false
    @State private var variableSpendingEntry: Double = 0

    /// Day-to-day spending logged during the target month (from the widget or Home).
    private var loggedThisMonth: Double { viewModel.spendLog.total(forMonth: targetMonth) }
    @State private var assetSheetContext: AssetSheetContext? = nil
    @State private var deltaMagnitudes: [UUID: Double] = [:]
    @State private var deltaIsIncrease: [UUID: Bool] = [:]

    var body: some View {
        ZStack {
            OttyBackgroundView()

            Group {
                switch step {
                case .intro:
                    introContent
                case .spending:
                    spendingContent
                case .assets:
                    assetsContent
                case .celebration:
                    celebrationContent
                }
            }
            .padding()
            .id(step)
            .transition(.asymmetric(
                insertion: .move(edge: goingForward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: goingForward ? .leading : .trailing).combined(with: .opacity)
            ))
            .animation(.easeInOut(duration: 0.5), value: step)
        }
        .simultaneousGesture(
            // simultaneousGesture (not onTapGesture) so this fires ALONGSIDE
            // whatever else handles the tap instead of claiming it exclusively
            // — a plain onTapGesture here would intercept taps meant for the
            // Next/Finish buttons and the delta +/- controls, making them
            // unresponsive (the same bug we already fixed once in the wizard's
            // spending step).
            TapGesture().onEnded {
                hideKeyboard()
            }
        )
        .onAppear {
            // Start from what they logged during the month (widget or Home), if anything.
            if variableSpendingEntry == 0 && loggedThisMonth > 0 {
                variableSpendingEntry = loggedThisMonth.rounded()
            }
            oldProjectedBalance = viewModel.projectedEndingBalance
            displayedBalance = oldProjectedBalance
            oldNetWorth = viewModel.profile.totalEquity
            viewModel.homeRevealStartingBalance = oldProjectedBalance
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func goTo(_ newStep: CheckInStep, forward: Bool = true) {
        goingForward = forward
        withAnimation(.easeInOut(duration: 0.5)) {
            step = newStep
        }
    }

    private func newBalance(for asset: Asset) -> Double {
        let magnitude = deltaMagnitudes[asset.id] ?? 0
        let signedDelta = (deltaIsIncrease[asset.id] ?? true) ? magnitude : -magnitude
        return max(asset.balance + signedDelta, 0)
    }

    private func applyAssetDeltas() {
        for index in viewModel.profile.assets.indices {
            let asset = viewModel.profile.assets[index]
            guard let magnitude = deltaMagnitudes[asset.id], magnitude != 0 else { continue }
            let signedDelta = (deltaIsIncrease[asset.id] ?? true) ? magnitude : -magnitude
            viewModel.profile.assets[index].balance = max(asset.balance + signedDelta, 0)
        }
        viewModel.notifyDataChanged()
        viewModel.save()
        deltaMagnitudes = [:]
        deltaIsIncrease = [:]
    }

    // MARK: - Intro

    private var introContent: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 52))
                .foregroundStyle(OttyTheme.primary)

            Text("Quick monthly check-in")
                .font(OttyTheme.headline(26))
                .foregroundStyle(OttyTheme.textPrimary)
                .multilineTextAlignment(.center)

            Text("Keeping your numbers current helps your plan stay accurate — small drifts in spending or balances add up over decades. This takes under a minute: just your spending this month, and a quick glance at your balances.")
                .font(.system(size: 15))
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Spacer()

            Button {
                goTo(.spending)
            } label: {
                Text("Let's go")
            }
            .buttonStyle(.ottyPrimary)

            Button("Not now") {
                viewModel.recordCheckInDismissed()
                isPresented = false
            }
            .font(.subheadline)
            .foregroundStyle(OttyTheme.primary)

            if viewModel.isSecondCheckInPrompt {
                Button("Skip for this month") {
                    viewModel.recordCheckInSkipped()
                    isPresented = false
                }
                .font(.footnote)
                .foregroundStyle(OttyTheme.textSecondary)
            }
        }
    }

    // MARK: - Spending

    private var spendingContent: some View {
        VStack(spacing: 20) {
            Spacer()

            Text("How much did you spend on everything else in \(viewModel.monthDisplayName(targetMonth))?")
                .font(OttyTheme.headline(22))
                .foregroundStyle(OttyTheme.textPrimary)
                .multilineTextAlignment(.center)

            Text("Just the variable stuff — groceries, dining out, fun. Your fixed costs (rent, mortgage, utilities) are already accounted for.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            LiveCurrencyField(placeholder: "0", value: $variableSpendingEntry)
                .font(.system(size: 40, weight: .bold, design: .serif))
                .foregroundStyle(OttyTheme.textPrimary)
                .multilineTextAlignment(.center)
                // Keeps the currency symbol next to the number instead of at the screen's edge.
                .fixedSize()

            if loggedThisMonth > 0 {
                Text("You logged \(loggedThisMonth, format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) in Otty this month, so we filled that in. Add anything you didn't log.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(OttyTheme.primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            VStack(spacing: 2) {
                Text("Fixed costs this month: \(viewModel.currentMonthlyFixedTotal, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))")
                Text("Total: \(viewModel.currentMonthlyFixedTotal + variableSpendingEntry, format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) · Budget: \(viewModel.monthlyBudget, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))/mo")
            }
            .font(.caption)
            .foregroundStyle(OttyTheme.textSecondary)

            Spacer()

            Button {
                saveSpending(variableSpendingEntry)
            } label: {
                Text("Next")
            }
            .buttonStyle(.ottyPrimary)
            // An empty answer isn't "I spent nothing": it would go into the history as $0.
            .disabled(variableSpendingEntry <= 0)
            .opacity(variableSpendingEntry <= 0 ? 0.5 : 1)

            let planned = viewModel.profile.spending.variableMonthlySpending
            if planned > 0 {
                Button("Same as planned (\(planned.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))))") {
                    saveSpending(planned)
                }
                .font(.subheadline)
                .foregroundStyle(OttyTheme.primary)
            }
        }
    }

    private func saveSpending(_ variable: Double) {
        viewModel.setActualSpending(viewModel.currentMonthlyFixedTotal + variable, forMonth: targetMonth)
        viewModel.save()
        goTo(.assets)
    }

    // MARK: - Assets

    private var assetsContent: some View {
        VStack(spacing: 12) {
            Text("Any changes to your balances?")
                .font(OttyTheme.headline(22))
                .foregroundStyle(OttyTheme.textPrimary)

            Text("Enter how much each went up or down since last time. Leave it empty if nothing changed.")
                .font(.system(size: 14))
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(viewModel.profile.assets) { asset in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(asset.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(OttyTheme.textPrimary)
                                Spacer()
                                Text(asset.balance, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                    .font(.subheadline)
                                    .foregroundStyle(OttyTheme.textSecondary)
                                Button {
                                    assetSheetContext = .edit(asset)
                                } label: {
                                    Image(systemName: "pencil.circle")
                                        .foregroundStyle(OttyTheme.textSecondary.opacity(0.6))
                                }
                            }

                            HStack(spacing: 8) {
                                HStack(spacing: 0) {
                                    Button {
                                        deltaIsIncrease[asset.id] = false
                                    } label: {
                                        Image(systemName: "minus")
                                            .frame(width: 34, height: 30)
                                            .foregroundStyle((deltaIsIncrease[asset.id] ?? true) ? OttyTheme.textSecondary : .white)
                                            .background((deltaIsIncrease[asset.id] ?? true) ? Color.clear : OttyTheme.warning)
                                    }
                                    Button {
                                        deltaIsIncrease[asset.id] = true
                                    } label: {
                                        Image(systemName: "plus")
                                            .frame(width: 34, height: 30)
                                            .foregroundStyle((deltaIsIncrease[asset.id] ?? true) ? .white : OttyTheme.textSecondary)
                                            .background((deltaIsIncrease[asset.id] ?? true) ? OttyTheme.primary : Color.clear)
                                    }
                                }
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(OttyTheme.primary.opacity(0.25), lineWidth: 1))

                                LiveCurrencyField(
                                    placeholder: "0",
                                    value: Binding(
                                        get: { deltaMagnitudes[asset.id] ?? 0 },
                                        set: { deltaMagnitudes[asset.id] = max($0, 0) }
                                    )
                                )
                                .ottyPillField()

                                if (deltaMagnitudes[asset.id] ?? 0) != 0 {
                                    Text(newBalance(for: asset), format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                                        .font(.caption)
                                        .foregroundStyle(OttyTheme.numberAccent)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .ottyCard(padding: 16)
                    }
                }
            }

            Button {
                applyAssetDeltas()
                isReCompletingThisMonth = viewModel.completedCheckInMonths.contains(targetMonth)
                viewModel.recordCheckInCompleted(forMonth: targetMonth)
                // Only counts toward the review-prompt cadence on a fresh
                // completion — re-doing an old month isn't the same kind
                // of "just built the habit" moment.
                if !isReCompletingThisMonth {
                    ReviewPromptManager.recordCheckInCompleted()
                }
                goTo(.celebration)
            } label: {
                Text("Finish")
            }
            .buttonStyle(.ottyPrimary)
        }
        .sheet(item: $assetSheetContext) { context in
            AddAssetSheet(viewModel: viewModel, context: context)
        }
    }

    // MARK: - Celebration

    private var statusColor: Color {
        switch viewModel.result.status {
        case .green: return OttyTheme.primary
        case .yellow: return .yellow
        case .warning: return .orange
        case .red: return OttyTheme.warning
        }
    }

    private var statusIcon: String {
        switch viewModel.result.status {
        case .green: return "checkmark"
        case .yellow: return "exclamationmark"
        case .warning: return "exclamationmark.triangle.fill"
        case .red: return "xmark"
        }
    }

    private var balanceDelta: Double {
        viewModel.projectedEndingBalance - oldProjectedBalance
    }

    private static let netWorthMilestones: [Double] = [50_000, 100_000, 250_000, 500_000, 1_000_000, 2_000_000, 5_000_000, 10_000_000]

    /// The highest milestone crossed THIS check-in that hasn't already been
    /// celebrated before (via highestMilestoneCelebrated) — prevents
    /// re-showing the same milestone repeatedly if net worth dips below a
    /// threshold and crosses it again later.
    private var crossedMilestone: Double? {
        let newNetWorth = viewModel.profile.totalEquity
        return Self.netWorthMilestones.last { milestone in
            oldNetWorth < milestone && newNetWorth >= milestone && milestone > viewModel.highestMilestoneCelebrated
        }
    }

    private func formattedMilestone(_ value: Double) -> String {
        value.formatted(.currency(code: AppCurrency.code).notation(.compactName))
    }

    /// The status recorded at the PREVIOUS check-in — projectionHistory already
    /// includes THIS check-in's freshly-recorded snapshot by the time we reach
    /// this screen (recordCheckInCompleted runs before goTo(.celebration)), so
    /// the second-most-recent entry is the one to compare against.
    private var previousStatus: RunwayStatus? {
        let sorted = viewModel.projectionHistory.sorted { $0.monthKey > $1.monthKey }
        guard sorted.count >= 2 else { return nil }
        return sorted[1].status
    }

    private func statusLabel(_ status: RunwayStatus) -> String {
        switch status {
        case .green: return "On Track"
        case .yellow: return "At Risk"
        case .warning: return "Temporary Gap"
        case .red: return "Off Track"
        }
    }

    /// Higher = healthier. Matches the app's existing color-severity ordering
    /// (green < yellow < orange/warning < red), not just the enum's declaration
    /// order.
    private func statusRank(_ status: RunwayStatus) -> Int {
        switch status {
        case .red: return 0
        case .warning: return 1
        case .yellow: return 2
        case .green: return 3
        }
    }

    private var statusChange: (text: String, improved: Bool)? {
        guard let previousStatus, previousStatus != viewModel.result.status else { return nil }
        let improved = statusRank(viewModel.result.status) > statusRank(previousStatus)
        let text = "\(improved ? "Your plan improved" : "Your plan shifted") from \(statusLabel(previousStatus)) to \(statusLabel(viewModel.result.status)) this month."
        return (text, improved)
    }

    private var celebrationContent: some View {
        VStack(spacing: 20) {
            Spacer()

            // The plan's current status, reusing StatusCard's color/icon logic —
            // a satisfying pop-in makes the check-in feel like it actually did
            // something, rather than just a generic checkmark every time.
            Circle()
                .fill(statusColor)
                .frame(width: 68, height: 68)
                .overlay(
                    Image(systemName: statusIcon)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.white)
                )
                .scaleEffect(showStatusPop ? 1.0 : 0.4)
                .opacity(showStatusPop ? 1 : 0)

            Text("All set!")
                .font(OttyTheme.headline(28))
                .foregroundStyle(OttyTheme.textPrimary)

            Text(isReCompletingThisMonth ? "This month's check-in has been updated." : "Your spending is saved and your balances are up to date.")
                .font(.subheadline)
                .foregroundStyle(OttyTheme.textSecondary)

            if let milestone = celebratedMilestone, showMilestone {
                VStack(spacing: 6) {
                    Text("🎉")
                        .font(.system(size: 36))
                    Text("You crossed \(formattedMilestone(milestone))!")
                        .font(.system(size: 18, weight: .bold, design: .serif))
                        .foregroundStyle(OttyTheme.numberAccent)
                    Text("Your net worth reached a new milestone.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(OttyTheme.numberAccent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .transition(.scale.combined(with: .opacity))
            }

            if let statusChange {
                HStack(spacing: 6) {
                    Image(systemName: statusChange.improved ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                    Text(statusChange.text)
                }
                .font(.system(size: 13, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(statusChange.improved ? OttyTheme.primary : OttyTheme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background((statusChange.improved ? OttyTheme.primary : OttyTheme.textSecondary).opacity(0.1))
                .clipShape(Capsule())
                .padding(.horizontal, 24)
            }

            if viewModel.checkInStreak > 1 {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(.orange)
                    Text("\(viewModel.checkInStreak)-month check-in streak!")
                        .font(.subheadline.bold())
                        .foregroundStyle(OttyTheme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
                .clipShape(Capsule())
            }

            VStack(spacing: 6) {
                Text("Projected balance").ottyEyebrow()
                Text(displayedBalance, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.numberAccent)
                    .contentTransition(.numericText())

                // Makes the actual impact of THIS check-in tangible — without
                // this, a subtle digit-roll on one number was easy to miss
                // entirely, especially when the change was small.
                if showDelta && abs(balanceDelta) > 1 {
                    HStack(spacing: 4) {
                        Image(systemName: balanceDelta >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.caption.bold())
                        Text("\(balanceDelta >= 0 ? "+" : "-")\(abs(balanceDelta), format: .currency(code: AppCurrency.code).precision(.fractionLength(0))) since last check-in")
                            .font(.caption.bold())
                    }
                    .foregroundStyle(balanceDelta >= 0 ? OttyTheme.primary : OttyTheme.warning)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background((balanceDelta >= 0 ? OttyTheme.primary : OttyTheme.warning).opacity(0.12))
                    .clipShape(Capsule())
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: .infinity)
            .ottyCard()
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) {
                    showStatusPop = true
                }
                if let milestone = crossedMilestone {
                    celebratedMilestone = milestone
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.6).delay(0.3)) {
                        showMilestone = true
                    }
                    viewModel.highestMilestoneCelebrated = milestone
                    viewModel.save()
                }
                withAnimation(.easeOut(duration: 1.4).delay(0.15)) {
                    displayedBalance = viewModel.projectedEndingBalance
                }
                withAnimation(.easeOut(duration: 0.4).delay(1.4)) {
                    showDelta = true
                }
                // Waits until the celebration's own animations have
                // settled (balance count-up + delta reveal finish around
                // 1.8s) so the prompt never interrupts that moment — it
                // follows it. Never fires on a re-completion of an old
                // month, since that isn't the same fresh, positive moment.
                if !isReCompletingThisMonth, ReviewPromptManager.shouldRequestReview(currentStatus: viewModel.result.status) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        requestReview()
                        ReviewPromptManager.recordPromptShown()
                    }
                }
            }

            Spacer()

            Button {
                viewModel.pendingTabSelection = 0
                viewModel.shouldAnimateHomeReveal = true
                isPresented = false
            } label: {
                Text("See updated plan")
            }
            .buttonStyle(.ottyPrimary)
        }
    }
}
