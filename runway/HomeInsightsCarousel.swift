import SwiftUI

/// A single swipeable carousel below the main status tile, combining
/// everything from "worth knowing right now" content: situational plan tips
/// first (priority — these are the ones that actually need attention), then
/// asset allocation, then the peer comparison (or a prompt to enable it),
/// then a rotating retirement fact. Consolidating these avoids crowding Home
/// with a long stack of individually-scrolled cards.
struct HomeInsightsCarousel: View {
    let tips: [PlanTip]
    let profile: FinancialProfile
    let assetHistory: [AssetHistoryEntry]
    let showPeerComparison: Bool
    let onEnablePeerComparison: () -> Void
    var onAddressGap: (() -> Void)? = nil

    @State private var selectedIndex: Int = 0
    @State private var pageHeights: [Int: CGFloat] = [:]

    private enum Page: Identifiable {
        case tip(PlanTip)
        case growthCheck
        case allocation
        case compare
        case funFact

        var id: String {
            switch self {
            case .tip(let tip): return "tip-\(tip.id)"
            case .growthCheck: return "growthCheck"
            case .allocation: return "allocation"
            case .compare: return "compare"
            case .funFact: return "funFact"
            }
        }
    }

    private var pages: [Page] {
        tips.map { Page.tip($0) } + [.growthCheck, .allocation, .compare, .funFact]
    }

    // Falls back to a sensible default before the first real measurement
    // lands, and while a not-yet-measured page is selected.
    private var currentHeight: CGFloat {
        pageHeights[selectedIndex] ?? 200
    }

    var body: some View {
        VStack(spacing: 6) {
            TabView(selection: $selectedIndex) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                    pageContent(for: page)
                        .padding(.horizontal, 2)
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(key: PageHeightPreferenceKey.self, value: [index: geo.size.height])
                            }
                        )
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: currentHeight)
            .animation(.easeInOut(duration: 0.25), value: currentHeight)
            .onPreferenceChange(PageHeightPreferenceKey.self) { newHeights in
                pageHeights.merge(newHeights, uniquingKeysWith: { _, new in new })
            }

            HStack(spacing: 6) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, _ in
                    Circle()
                        .fill(index == selectedIndex ? OttyTheme.primary : OttyTheme.textSecondary.opacity(0.3))
                        .frame(width: index == selectedIndex ? 7 : 5, height: index == selectedIndex ? 7 : 5)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: selectedIndex)
        }
    }

    @ViewBuilder
    private func pageContent(for page: Page) -> some View {
        switch page {
        case .tip(let tip):
            PlanTipCard(tip: tip, onAddressGap: onAddressGap)
        case .growthCheck:
            AssetGrowthCheckCard(profile: profile, assetHistory: assetHistory)
        case .allocation:
            AssetAllocationCard(profile: profile)
        case .compare:
            if showPeerComparison {
                PeerComparisonCard(profile: profile)
            } else {
                PeerComparisonEnablePromptCard(onEnable: onEnablePeerComparison)
            }
        case .funFact:
            RetirementFunFactCard()
        }
    }
}

private struct PageHeightPreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct PlanTipCard: View {
    let tip: PlanTip
    var onAddressGap: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: tip.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OttyTheme.numberAccent)
                Text(tip.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(OttyTheme.textPrimary)
            }
            Text(tip.message)
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if tip.showsAddressGapButton, let onAddressGap {
                Button {
                    onAddressGap()
                } label: {
                    HStack(spacing: 4) {
                        Text("See what to do")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(OttyTheme.primary)
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}

private struct PeerComparisonEnablePromptCard: View {
    let onEnable: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How you compare").ottyEyebrow()
            Text("See how your total assets and 401(k)/IRA balance compare to published national statistics for your age group.")
                .font(.system(size: 14))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("These are broad population figures, not personalized targets — comparison isn't for everyone, which is why this is off by default.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                onEnable()
            } label: {
                Text("Enable comparison")
            }
            .buttonStyle(.ottyPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}
