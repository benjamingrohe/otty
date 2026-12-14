import SwiftUI
import UIKit

/// Shown once, right after WelcomeView and before the onboarding wizard — a
/// short, swipeable carousel highlighting the app's core benefits before
/// asking for any real financial information. Reuses WelcomeView's exact
/// mascot-with-fallback pattern, so this never renders as a silently broken
/// image if the "OttyMascot" asset is missing.
struct OnboardingBenefitsView: View {
    var onGetStarted: () -> Void

    @State private var currentPage = 0

    private struct Benefit {
        let icon: String
        let title: String
        let body: String
    }

    private let benefits: [Benefit] = [
        Benefit(
            icon: "checkmark.circle",
            title: "Know exactly where you stand",
            body: "Otty shows you, in plain terms, whether your plan is on track for retirement — and exactly what to do if it's not."
        ),
        Benefit(
            icon: "calendar",
            title: "A monthly check-in, not a chore",
            body: "No transaction categorizing, no spreadsheets. Just one number a month — everything else updates itself."
        ),
        Benefit(
            icon: "slider.horizontal.3",
            title: "Explore your what-ifs",
            body: "Wondering if you could retire two years early, or afford that trip? Explore real scenarios before committing to anything."
        ),
        Benefit(
            icon: "lock",
            title: "Your data never leaves your phone",
            body: "No bank linking, no accounts, no cloud servers. Everything you enter stays right here, on your phone."
        )
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if currentPage < benefits.count - 1 {
                    Button {
                        onGetStarted()
                    } label: {
                        Text("Skip")
                            .font(.system(size: 15))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .frame(height: 24)

            TabView(selection: $currentPage) {
                ForEach(benefits.indices, id: \.self) { index in
                    benefitPage(benefits[index])
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 6) {
                ForEach(benefits.indices, id: \.self) { index in
                    Circle()
                        .fill(OttyTheme.primary)
                        .opacity(index == currentPage ? 1 : 0.3)
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.bottom, 20)

            Button {
                if currentPage < benefits.count - 1 {
                    withAnimation {
                        currentPage += 1
                    }
                } else {
                    onGetStarted()
                }
            } label: {
                Text(currentPage < benefits.count - 1 ? "Next" : "Get started")
            }
            .buttonStyle(.ottyPrimary)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ottyBackground()
    }

    @ViewBuilder
    private func benefitPage(_ benefit: Benefit) -> some View {
        VStack(spacing: 20) {
            Spacer()

            ZStack(alignment: .bottomTrailing) {
                mascotImage(size: 90)
                Circle()
                    .fill(OttyTheme.primary)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: benefit.icon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    )
                    .overlay(Circle().stroke(OttyTheme.cardBackground, lineWidth: 3))
            }

            Text(benefit.title)
                .font(OttyTheme.headline(24))
                .foregroundStyle(OttyTheme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Text(benefit.body)
                .font(.system(size: 15))
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
            Spacer()
        }
    }

    /// Falls back to a plain SF Symbol if the "OttyMascot" image asset isn't
    /// in the asset catalog — matches WelcomeView's exact same defensive
    /// pattern, so this never renders as a silently broken/blank image.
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
