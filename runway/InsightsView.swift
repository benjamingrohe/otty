import SwiftUI

/// The Insights tab — hosts everything that used to live behind a tap on the
/// compact Projected Balance chart on Home: the full trajectory chart,
/// drag-to-inspect asset breakdown, Asset Runway, the What-If Explorer entry
/// point, and the Year-by-Year debug view. Reused directly from
/// TrajectoryDetailView rather than rebuilt, since that view already existed
/// and worked well as pushed content — it works equally well as a tab root.
struct InsightsView: View {
    @Bindable var viewModel: ProfileViewModel

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    var body: some View {
        NavigationStack {
            TrajectoryDetailView(
                result: viewModel.result,
                currentYear: currentYear,
                profile: viewModel.profile,
                viewModel: viewModel
            )
        }
    }
}
