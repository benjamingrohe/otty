import SwiftUI

// MARK: - What opens from the Home card
//
// Gap you can bridge → choose a bridge (each with its cost) and add it to the plan.
// Gap you can't bridge → the lean years, what was checked, and ways through.
// Not supported → when the money runs out, and up to three ways back.

struct PlanDetailSheet: View {
    let summary: PlanStateSummary
    @Bindable var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var pendingBridge: Bridge?

    private typealias Calc = PlanStateCalculator

    var body: some View {
        NavigationStack {
            ZStack {
                OttyBackgroundView()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        switch summary.state {
                        case .bridgeableGap: bridgeContent
                        case .unbridgeableGap: noBridgeContent
                        case .notSupported: waysBackContent
                        case .comfortable, .tight: EmptyView()
                        }
                    }
                    .padding(20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                pendingBridge?.title ?? "",
                isPresented: Binding(get: { pendingBridge != nil }, set: { if !$0 { pendingBridge = nil } }),
                titleVisibility: .visible
            ) {
                Button("Add to my plan") {
                    if let bridge = pendingBridge {
                        viewModel.applyBridge(bridge.kind)
                        viewModel.scheduleHomeAnalysisRefresh(delayMilliseconds: 0)
                    }
                    pendingBridge = nil
                    dismiss()
                }
                Button("Cancel", role: .cancel) { pendingBridge = nil }
            } message: {
                Text("This becomes part of your plan. You can change or remove it any time in Profile, under Assets.")
            }
        }
    }

    // MARK: Gap you can bridge

    @ViewBuilder
    private var bridgeContent: some View {
        if let gap = summary.gap {
            titleBlock(
                eyebrow: "One thing to plan",
                title: "Cash runs short in \(PlanStateText.yearSpan(gap))",
                body: "About \(Calc.compactMoney(gap.totalShort)) over \(gap.years) year\(gap.years == 1 ? "" : "s"). Long term you're fine. How do you want to cover it?"
            )
            ForEach(gap.bridges) { bridge in
                bridgeCard(bridge)
            }
            Text("Just exploring? Nothing changes until you add one to your plan.")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    private func bridgeCard(_ bridge: Bridge) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(bridge.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                tag(bridge.covers ? "Covers it" : "Covers \(Calc.compactMoney(bridge.covered))", good: bridge.covers)
            }
            Text(bridge.detail)
                .font(.system(size: 14))
                .foregroundStyle(OttyTheme.textSecondary)
            Text(bridge.cost)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(OttyTheme.textPrimary)
            if bridge.covers {
                Button { pendingBridge = bridge } label: {
                    Text("Add to my plan")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .foregroundStyle(.white)
                        .background(OttyTheme.primary, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .ottyCard()
    }

    // MARK: Gap you can't bridge

    @ViewBuilder
    private var noBridgeContent: some View {
        if let gap = summary.gap {
            let recovers = gap.recoversYear.map { "Your plan recovers in \(String($0)). " } ?? ""
            titleBlock(
                eyebrow: "Not on track yet",
                title: "Cash runs out in \(String(gap.startYear))",
                body: "\(recovers)Until then, even with what you own, about \(Calc.compactMoney(gap.stillShort)) of bills can't be paid."
            )
            LeanYearsChart(gap: gap)
            checkedCard(gap)
            waysCard(title: "Ways through \(PlanStateText.yearSpan(gap))", ways: summary.waysThrough)
            Text("Borrowing is left out on purpose. Ask an advisor if you're considering it.")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }

    private func checkedCard(_ gap: GapAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What we checked").ottyEyebrow()
            checkedRow("Cash and savings", note: "Used up by \(String(gap.startYear)).", value: "—")
            checkedRow(
                "401(k), drawn early",
                note: gap.has401k ? "Penalty and tax included." : "No 401(k) that could be drawn early.",
                value: gap.has401k ? Calc.compactMoney(gap.early401kCovers) : "—"
            )
            checkedRow(
                "Your home",
                note: gap.hasHome ? "Sold at the start of the gap." : "No home that could be sold in time.",
                value: gap.hasHome ? Calc.compactMoney(gap.homeCovers) : "—"
            )
            Divider()
            HStack {
                Text("Still short").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(Calc.compactMoney(gap.stillShort))
                    .font(OttyTheme.headline(20))
                    .foregroundStyle(OttyTheme.warning)
            }
            Text("Money that arrives later can't pay these years' bills. Without a change, you'd have to borrow or cut back hard at short notice.")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .ottyCard()
    }

    private func checkedRow(_ title: String, note: String, value: String) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(OttyTheme.textPrimary)
                Text(note).font(.system(size: 13)).foregroundStyle(OttyTheme.textSecondary)
            }
            Spacer()
            Text(value).font(.system(size: 15, weight: .semibold)).foregroundStyle(OttyTheme.textPrimary)
        }
    }

    // MARK: Not supported

    @ViewBuilder
    private var waysBackContent: some View {
        let runOutAge = summary.runOutAge ?? summary.endAge
        titleBlock(
            eyebrow: "Not on track",
            title: "Money runs out at \(runOutAge)",
            body: "In \(String(summary.runOutYear ?? summary.currentYear)), \(summary.endAge - runOutAge) years before \(summary.endAge). Most plans get back on track with two or three smaller changes."
        )
        waysCard(title: summary.waysThrough.count == 1 ? "A way back" : "Ways back", ways: summary.waysThrough)
    }

    // MARK: Shared

    private func titleBlock(eyebrow: String, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow).ottyEyebrow()
            Text(title)
                .font(OttyTheme.headline(28))
                .foregroundStyle(OttyTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(body)
                .font(.system(size: 15))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func waysCard(title: String, ways: [WayThrough]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).ottyEyebrow()
            if ways.isEmpty {
                Text("No single change we tried is enough on its own. Try mixing a few in What if.")
                    .font(.system(size: 14))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            ForEach(ways) { way in
                VStack(alignment: .leading, spacing: 6) {
                    Text(way.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OttyTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        tag(way.result, good: way.works)
                        if way.isBigChange { tag("Big change", good: false) }
                    }
                    Text(way.detail)
                        .font(.system(size: 14))
                        .foregroundStyle(OttyTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if way.id != ways.last?.id { Divider() }
            }
            NavigationLink {
                WhatIfExplorerView(viewModel: viewModel)
            } label: {
                HStack {
                    Text("Build your own in What if")
                    Image(systemName: "chevron.right")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(OttyTheme.primary)
            }
            .padding(.top, 4)
        }
        .ottyCard()
    }

    private func tag(_ text: String, good: Bool) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(good ? OttyTheme.primary : OttyTheme.warning)
            .background((good ? OttyTheme.primary : OttyTheme.warning).opacity(0.12), in: Capsule())
            .fixedSize()
    }
}
