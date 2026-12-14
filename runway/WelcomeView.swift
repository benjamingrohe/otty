import SwiftUI
import UIKit

/// Shown once, to first-time users, before the onboarding wizard starts. Matches
/// the reference layout (headline treatment, button + caption below it) — mascot
/// artwork and final colors are placeholders for now per request.
struct WelcomeView: View {
    var onGetStarted: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            mascotImage(size: 120)

            VStack(spacing: 4) {
                Text("Your money,")
                    .font(OttyTheme.headline(38))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("for life.")
                    .font(OttyTheme.headlineItalic(38))
                    .foregroundStyle(OttyTheme.textPrimary)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 8)

            Text("Otty helps you see whether your savings will last as long as you do — and what to do if they won't.")
                .font(.system(size: 16))
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
            Spacer()

            VStack(spacing: 10) {
                Button {
                    onGetStarted()
                } label: {
                    HStack(spacing: 8) {
                        Text("Get started")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(.ottyPrimary)

                Text("Takes about 3 minutes · No account needed")
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ottyBackground()
    }

    /// Falls back to a plain SF Symbol if the "OttyMascot" image asset isn't in
    /// the asset catalog, so this never renders as a silently broken/blank image.
    @ViewBuilder
    private func mascotImage(size: CGFloat) -> some View {
        if UIImage(named: "OttyMascot") != nil {
            Image("OttyMascot")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "pawprint.fill")
                .font(.system(size: size * 0.5))
                .foregroundStyle(OttyTheme.primary)
                .frame(width: size, height: size)
        }
    }
}

