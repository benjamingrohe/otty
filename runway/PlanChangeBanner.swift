import SwiftUI

/// What was just added to the plan in one tap, and how to take it back.
struct PlanChangeConfirmation: Identifiable, Equatable {
    struct AssetBefore: Equatable {
        let assetID: UUID
        let plannedSaleYear: Int?
        let plannedEarlyAccessYear: Int?
    }

    let id = UUID()
    /// The change in the person's words, e.g. "Sell the house in 2031".
    let title: String
    /// The profile right after the change. Any later edit makes Undo meaningless, so the banner goes away.
    let fingerprint: Int
    let before: [AssetBefore]
}

/// Shown at the top of Home and Plan right after a change was added to the plan:
/// what was added, what the plan says now, and Undo.
struct PlanChangeBanner: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var bounce = 0

    private typealias Calc = PlanStateCalculator

    var body: some View {
        if let change = viewModel.planChangeConfirmation, change.fingerprint == viewModel.profileFingerprint {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: isGoodNews ? "checkmark.seal.fill" : "checkmark.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(OttyTheme.primary)
                        .symbolEffect(.bounce, value: bounce)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Added to your plan").ottyEyebrow()
                        Text(change.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(OttyTheme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(resultLine)
                            .font(.system(size: 15))
                            .foregroundStyle(OttyTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity)
                    }
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { viewModel.planChangeConfirmation = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OttyTheme.textSecondary)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                HStack(spacing: 6) {
                    Text("You can change it any time in Me, under Assets.")
                        .font(.system(size: 13))
                        .foregroundStyle(OttyTheme.textSecondary)
                    Spacer(minLength: 8)
                    Button("Undo") {
                        withAnimation(.easeInOut(duration: 0.25)) { viewModel.undoPlanChange() }
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OttyTheme.primary)
                }
            }
            .padding(16)
            .background(OttyTheme.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(OttyTheme.primary.opacity(0.25), lineWidth: 1))
            .transition(.move(edge: .top).combined(with: .opacity))
            .sensoryFeedback(.success, trigger: change.id)
            .onAppear { bounce += 1 }
            .animation(.easeInOut(duration: 0.25), value: resultLine)
        }
    }

    private var plan: PlanStateSummary? {
        viewModel.isHomeAnalysisCurrent ? viewModel.homeAnalysis?.planState : nil
    }

    private var isGoodNews: Bool {
        plan?.state == .comfortable || plan?.state == .tight
    }

    /// What the plan says now, in one sentence. Waits for the fresh calculation so it never
    /// repeats the old answer.
    private var resultLine: String {
        guard let plan else { return "Updating your plan…" }
        let left = "Left at \(plan.endAge): \(Calc.compactMoney(plan.leftAtEnd))."
        switch plan.state {
        case .comfortable:
            return "Every year is paid for now. \(left)"
        case .tight:
            return "Every year is paid for now, with a thin cushion. \(left)"
        case .bridgeableGap, .unbridgeableGap:
            if let gap = plan.gap {
                return "That helps, but cash still runs short in \(PlanStateText.yearSpan(gap)). Your plan card shows what's left."
            }
            return "That helps, but there's still a gap. Your plan card shows what's left."
        case .notSupported:
            return "That helps, but the money still runs out at \(plan.runOutAge ?? plan.endAge)."
        }
    }
}
