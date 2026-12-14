import SwiftUI

/// A bolder, more distinct label for entry points into standalone tools —
/// "Can I Afford This?", "Create a Scenario" — visually separated from the
/// app's regular flat-tile navigation via an inverted dark-sage surface
/// with a terracotta icon badge, so these read as a deliberate step into
/// something different rather than routine navigation. Designed as a pure
/// label (no button/tap-handling of its own) so it drops straight into a
/// NavigationLink's or Button's own `label:` closure, matching how the
/// app's regular tile links are already structured.
struct PremiumLaunchLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(OttyTheme.numberAccent)
                .frame(width: 38, height: 38)
                .overlay(
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OttyTheme.cardBackground)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(OttyTheme.cardBackground)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(OttyTheme.cardBackground.opacity(0.7))
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(OttyTheme.cardBackground)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .background(OttyTheme.primary)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
