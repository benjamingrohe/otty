import SwiftUI

struct OnboardingCompletionView: View {
    var onFinish: () -> Void

    @State private var isAnalyzing = true
    @State private var progress: Double = 0
    @State private var iconScale: CGFloat = 0.8
    @State private var iconOpacity: Double = 0

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(OttyTheme.primary)
                    .frame(width: 90, height: 90)
                    .shadow(color: OttyTheme.primary.opacity(0.3), radius: 16, y: 8)

                if isAnalyzing {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 74, height: 74)
                        .rotationEffect(.degrees(-90))
                }

                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
            }
            .scaleEffect(iconScale)
            .opacity(iconOpacity)

            Text(isAnalyzing ? "Thanks for adding your details!" : "Your plan is ready.")
                .font(OttyTheme.headline(26))
                .foregroundStyle(OttyTheme.textPrimary)
                .multilineTextAlignment(.center)
                .opacity(iconOpacity)

            Text(isAnalyzing ? "We're analyzing your results..." : "Otty has calculated your retirement runway based on your inputs.")
                .font(.system(size: 15))
                .foregroundStyle(OttyTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .id(isAnalyzing)
                .transition(.opacity)

            if !isAnalyzing {
                Button {
                    onFinish()
                } label: {
                    HStack(spacing: 6) {
                        Text("View my results")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(.ottyPrimary)
                .padding(.horizontal, 32)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }

            Spacer()
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ottyBackground()
        .onAppear {
            withAnimation(.easeOut(duration: 0.4)) {
                iconScale = 1.0
                iconOpacity = 1.0
            }
            withAnimation(.easeInOut(duration: 3.0)) {
                progress = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                withAnimation(.spring()) {
                    isAnalyzing = false
                }
            }
        }
    }
}
