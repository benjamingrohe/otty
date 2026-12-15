import SwiftUI

/// The Life Events tab — a draggable vertical timeline of the person's
/// life, showing existing financial facts, placed hypothetical life
/// events, their own retirement target, and (once any events exist) the
/// recalculated plan itself: the same PremiumStatusCard used on Home,
/// fed a projection computed with those events applied instead of the
/// person's unmodified plan.
struct LifeEventsView: View {
    @Bindable var viewModel: ProfileViewModel

    @State private var isShowingTemplatePicker = false
    @State private var editingEvent: LifeEvent?
    @State private var editingAssetContext: AssetSheetContext?
    @State private var editingIncomeContext: IncomeSheetContext?
    @State private var planSummary: LifeEventsPlanSummary?
    @State private var isCalculating = false
    /// Which chart (if any) shows beside the timeline. Stored as a plain
    /// UI preference — it isn't part of the person's financial data, so it
    /// lives outside the profile and can never touch what gets saved there.
    @AppStorage("lifeEventsChartLayer") private var chartLayer: TimelineChartLayer = .liquidAssets

    private var hasEvents: Bool {
        !viewModel.profile.lifeEventsPlan.events.isEmpty
    }

    private var hasRetirementTarget: Bool {
        viewModel.profile.lifeEventsPlan.desiredRetirementYear != nil
    }

    private var hasExistingFacts: Bool {
        let currentYear = Calendar.current.component(.year, from: Date())
        return !existingTimelineFacts(profile: viewModel.profile, currentYear: currentYear).isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if hasEvents || hasRetirementTarget || hasExistingFacts {
                    VStack(spacing: 0) {
                        ScrollView {
                            VStack(spacing: 16) {
                                if hasEvents {
                                    summarySection
                                }
                                chartLayerPicker
                                LifeEventsTimelineView(
                                    viewModel: viewModel,
                                    computedRetirementAge: planSummary?.retirementSummary.retirementAge,
                                    yearByYear: planSummary?.result.yearByYear ?? [],
                                    chartLayer: chartLayer,
                                    runOutYearIndex: planSummary?.result.yearsUntilMoneyRunsOut,
                                    onTapEvent: { event in
                                        editingEvent = event
                                    },
                                    onTapFact: { fact in
                                        if let assetID = fact.relatedAssetID,
                                           let asset = viewModel.profile.assets.first(where: { $0.id == assetID }) {
                                            editingAssetContext = .edit(asset)
                                        } else if let sourceID = fact.relatedIncomeSourceID,
                                                  let source = viewModel.profile.incomeSources.first(where: { $0.id == sourceID }) {
                                            editingIncomeContext = .edit(source)
                                        }
                                    }
                                )
                            }
                        }
                        if let planSummary {
                            EndOfPlanBalanceFooter(
                                yearByYear: planSummary.result.yearByYear,
                                startYear: Calendar.current.component(.year, from: Date())
                            )
                        }
                    }
                } else {
                    emptyState
                }
            }
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        TrajectoryDetailView(
                            result: viewModel.result,
                            currentYear: Calendar.current.component(.year, from: Date()),
                            profile: viewModel.profile,
                            viewModel: viewModel
                        )
                    } label: {
                        Label("Balance over time", systemImage: "chart.xyaxis.line")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            isShowingTemplatePicker = true
                        } label: {
                            Label("Add a life event", systemImage: "calendar.badge.plus")
                        }
                        if !hasRetirementTarget {
                            Button {
                                setDefaultRetirementTarget()
                            } label: {
                                Label("Set retirement target", systemImage: "target")
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $isShowingTemplatePicker) {
                LifeEventTemplatePickerView(viewModel: viewModel) { newEvent in
                    viewModel.profile.lifeEventsPlan.events.append(newEvent)
                    viewModel.save()
                }
            }
            .sheet(item: $editingEvent) { event in
                LifeEventCustomizeView(
                    template: event.templateType,
                    viewModel: viewModel,
                    existingEvent: event,
                    onSave: { updated in
                        if let index = viewModel.profile.lifeEventsPlan.events.firstIndex(where: { $0.id == updated.id }) {
                            viewModel.profile.lifeEventsPlan.events[index] = updated
                            viewModel.save()
                        }
                    },
                    onDelete: {
                        viewModel.profile.lifeEventsPlan.events.removeAll { $0.id == event.id }
                        viewModel.save()
                    }
                )
            }
            .sheet(item: $editingAssetContext) { context in
                AddAssetSheet(viewModel: viewModel, context: context)
            }
            .sheet(item: $editingIncomeContext) { context in
                AddIncomeSheet(viewModel: viewModel, context: context)
            }
            // Re-runs whenever the events or the retirement target change —
            // LifeEventsPlan is Hashable (hence Equatable), so SwiftUI can
            // tell on its own when a genuinely new recalculation is needed,
            // without any manual dirty-tracking.
            .task(id: viewModel.profile.lifeEventsPlan) {
                await recalculate()
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        if isCalculating && planSummary == nil {
            HStack(spacing: 10) {
                ProgressView()
                Text("Recalculating your plan…")
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(OttyTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.top, 12)
        } else if let planSummary {
            PremiumStatusCard(
                status: planSummary.result.status,
                summary: planSummary.retirementSummary,
                goal: viewModel.profile.goal,
                viewModel: viewModel,
                contextCaption: contextCaption(for: planSummary)
            )
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .overlay(alignment: .topTrailing) {
                if isCalculating {
                    ProgressView()
                        .tint(.white)
                        .padding(28)
                }
            }
        }
    }

    /// Chooses what the lane beside the timeline shows — liquid assets,
    /// cash flow, or nothing. Off gives the tiles their full width back;
    /// the lane costs about 90pt of it.
    private var chartLayerPicker: some View {
        HStack(spacing: 10) {
            Text("Chart")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OttyTheme.textSecondary)
            Picker("Chart", selection: $chartLayer) {
                ForEach(TimelineChartLayer.allCases) { layer in
                    Text(layer.rawValue).tag(layer)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 280)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
    }

    /// What the status card's numbers assume, in plain words — written
    /// because the card and the timeline below it are two different
    /// scenarios and nothing on screen said so, which read as a bug when
    /// their balances differed.
    ///
    /// When a retirement age was found, the card is a HYPOTHETICAL (all
    /// work income stops at that age) and the timeline is the actual
    /// plan. When none works (the red fallback), the card is already the
    /// actual plan with life events applied, so telling someone it
    /// "assumes all income stops" would be wrong — the wording changes
    /// instead of just the color.
    private func contextCaption(for planSummary: LifeEventsPlanSummary) -> String {
        let summary = planSummary.retirementSummary
        let result = planSummary.result
        let currentYear = Calendar.current.component(.year, from: Date())

        guard let retirementAge = summary.retirementAge else {
            return "This is your actual plan with your life events applied, not a what-if. No retirement age fully works yet — your timeline below shows where it runs out."
        }

        let whenText = summary.canRetireToday ? "today" : "at age \(retirementAge)"
        var text = "These figures assume you stop ALL work income \(whenText)."

        if result.status != .green, let firstGapIndex = result.firstShortfallYear {
            let gapStart = currentYear + firstGapIndex
            if let recoveryIndex = result.shortfallRecoveryYearIndex {
                text += " Your timeline below shows your actual plan, including the temporary gap around \(gapStart)–\(currentYear + recoveryIndex)."
            } else {
                text += " Your timeline below shows your actual plan, including a shortfall starting around \(gapStart)."
            }
        } else {
            text += " Your timeline below reflects your actual, entered plan instead, which may differ."
        }
        return text
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 40))
                .foregroundStyle(OttyTheme.primary.opacity(0.5))
            Text("Map out what's ahead")
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(OttyTheme.textPrimary)
            Text("Add moves, milestones, and big changes to see how they'd affect your plan.")
                .font(.subheadline)
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button {
                isShowingTemplatePicker = true
            } label: {
                Text("Add a life event")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(OttyTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    /// The only current entry point for setting a retirement target, since
    /// there's no template-picker equivalent for it — defaults to 10 years
    /// out, landing it on the visible timeline immediately so it's
    /// discoverable and draggable right away rather than needing a
    /// separate "where did it go" hunt.
    private func setDefaultRetirementTarget() {
        let currentYear = Calendar.current.component(.year, from: Date())
        viewModel.profile.lifeEventsPlan.desiredRetirementYear = currentYear + 10
        viewModel.save()
    }

    /// Runs the full recalculation off the main thread — this re-runs the
    /// retirement-age solver too (potentially dozens of full projections),
    /// so it must never block scrolling or the drag gesture while it's in
    /// flight. isCalculating drives the spinner shown in summarySection.
    private func recalculate() async {
        isCalculating = true
        let currentYear = Calendar.current.component(.year, from: Date())
        let profileSnapshot = viewModel.profile
        let summary = await Task.detached(priority: .userInitiated) {
            LifeEventsProjectionCalculator.summarize(baseProfile: profileSnapshot, currentYear: currentYear)
        }.value
        planSummary = summary
        isCalculating = false
    }
}
