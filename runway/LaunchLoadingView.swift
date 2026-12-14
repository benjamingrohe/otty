import SwiftUI
import UIKit

struct LaunchLoadingView: View {
    var onFinished: () -> Void = {}

    @State private var wordmarkOpacity: Double = 0
    @State private var messageIndex = 0

    // Total sequence timing — sums to ~2.6s, under the 3s ceiling.
    private let dotDuration: Double = 0.2
    private let swirlDuration: Double = 1.1
    private let revealDuration: Double = 0.5
    private let holdDuration: Double = 0.5
    private var totalDuration: Double { dotDuration + swirlDuration + revealDuration + holdDuration }

    private let messages = [
        "Loading your plan...",
        "Getting things ready..."
    ]

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            AnimatedMascotReveal(
                dotDuration: dotDuration,
                swirlDuration: swirlDuration,
                revealDuration: revealDuration
            )
            .frame(width: 120, height: 120)

            Text("otty")
                .font(OttyTheme.headline(28))
                .foregroundStyle(OttyTheme.textPrimary)
                .opacity(wordmarkOpacity)

            Spacer()

            Text(messages[messageIndex])
                .font(.subheadline)
                .foregroundStyle(OttyTheme.textSecondary)
                .id(messageIndex)
                .transition(.opacity)
                .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ottyBackground()
        .contentShape(Rectangle())
        .onTapGesture {
            // Tap-to-skip — a forced multi-second wait on every single launch gets
            // old fast, especially during testing.
            finish()
        }
        .onAppear {
            withAnimation(.easeIn(duration: 0.4).delay(dotDuration + swirlDuration)) {
                wordmarkOpacity = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + totalDuration / 2) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    messageIndex = min(1, messages.count - 1)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + totalDuration) {
                finish()
            }
        }
    }

    private func finish() {
        onFinished()
    }
}

/// The dot -> swirl -> mascot reveal animation. Sequenced entirely with SwiftUI's
/// standard animation primitives (no path morphing, since the mascot is a raster
/// image, not vector data we have programmatically) — an abstract spinning arc
/// grows from a small dot, then crossfades into the real mascot image with a
/// small settle-bounce, which reads as the swirl "resolving into" the mascot.
private struct AnimatedMascotReveal: View {
    let dotDuration: Double
    let swirlDuration: Double
    let revealDuration: Double

    @State private var dotOpacity: Double = 0
    @State private var swirlScale: CGFloat = 0.15
    @State private var swirlTrim: CGFloat = 0.06
    @State private var swirlRotation: Double = 0
    @State private var swirlOpacity: Double = 1

    @State private var mascotOpacity: Double = 0
    @State private var mascotScale: CGFloat = 0.85

    var body: some View {
        ZStack {
            // The abstract swirl — a rotating, growing arc that stands in for the
            // mascot before it "resolves."
            Circle()
                .trim(from: 0, to: swirlTrim)
                .stroke(OttyTheme.primary, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(swirlRotation))
                .scaleEffect(swirlScale)
                .opacity(swirlOpacity)

            mascotImage
                .scaleEffect(mascotScale)
                .opacity(mascotOpacity)
        }
        .onAppear { runSequence() }
    }

    private func runSequence() {
        // Phase 1: the dot appears.
        withAnimation(.easeOut(duration: dotDuration)) {
            dotOpacity = 1
        }

        // Phase 2: it grows and spins into the swirl, starting right after.
        DispatchQueue.main.asyncAfter(deadline: .now() + dotDuration) {
            withAnimation(.easeOut(duration: swirlDuration)) {
                swirlScale = 1.0
                swirlTrim = 0.82
            }
            withAnimation(.linear(duration: swirlDuration)) {
                swirlRotation = 3 * 360
            }
        }

        // Phase 3: crossfade from the swirl into the real mascot, with a small
        // settle-bounce so it feels like it "arrives" rather than just appearing.
        DispatchQueue.main.asyncAfter(deadline: .now() + dotDuration + swirlDuration) {
            withAnimation(.easeOut(duration: revealDuration * 0.5)) {
                swirlOpacity = 0
            }
            withAnimation(.easeIn(duration: revealDuration * 0.6)) {
                mascotOpacity = 1
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                mascotScale = 1.0
            }
        }
    }

    /// Falls back to a plain SF Symbol if the "OttyMascot" image asset isn't in
    /// the asset catalog, so this never renders as a silently broken/blank image.
    @ViewBuilder
    private var mascotImage: some View {
        if UIImage(named: "OttyMascot") != nil {
            Image("OttyMascot")
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 60))
                .foregroundStyle(OttyTheme.primary)
        }
    }
}
