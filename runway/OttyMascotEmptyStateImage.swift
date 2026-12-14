import SwiftUI
import UIKit

/// A muted, greyscale version of the Otty mascot — used in place of a
/// generic SF Symbol for "nothing here yet" empty states (no assets, no
/// fixed expenses, no income sources), so even an empty screen still reads
/// as part of the app rather than a blank system placeholder. Falls back to
/// a plain SF Symbol if the "OttyMascot" asset is missing, matching the same
/// defensive pattern already used everywhere else the mascot appears
/// (WelcomeView, OnboardingBenefitsView).
struct OttyMascotEmptyStateImage: View {
    var size: CGFloat = 60

    var body: some View {
        Group {
            if UIImage(named: "OttyMascot") != nil {
                Image("OttyMascot")
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "pawprint.fill")
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.15)
            }
        }
        .frame(width: size, height: size)
        .grayscale(1.0)
        .opacity(0.35)
    }
}
