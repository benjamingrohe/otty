import SwiftUI
import UIKit

enum OttyTheme {
    // MARK: Colors (approximated from reference screens)

    static let primaryLight = Color(red: 0.290, green: 0.470, blue: 0.415)   // lighter teal (button top)
    static let primary = Color(red: 0.239, green: 0.420, blue: 0.369)        // deep pine/teal
    static let primaryDark = Color(red: 0.161, green: 0.310, blue: 0.271)    // darker teal (button bottom)
    static let textPrimary = Color(red: 0.098, green: 0.157, blue: 0.184)    // dark navy/charcoal
    static let textSecondary = Color(red: 0.45, green: 0.52, blue: 0.49)     // muted sage-grey
    static let cardBackground = Color(red: 0.99, green: 0.98, blue: 0.965)   // warm off-white/cream
    static let warning = Color(red: 0.82, green: 0.35, blue: 0.32)           // soft coral-red
    static let trackBackground = Color(red: 0.88, green: 0.895, blue: 0.885) // toggle track grey

    // The single source of truth for card inner padding — used by ottyCard() and
    // by any plain (non-card) element that needs to visually left-align with cards.
    static let cardPadding: CGFloat = 20

    static let backgroundGradient = LinearGradient(
        colors: [
            Color(red: 0.984, green: 0.973, blue: 0.949),
            Color(red: 0.941, green: 0.910, blue: 0.855)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Warm terracotta — reserved for headline numbers (balances, totals) so key
    /// figures stand out from the teal used for buttons/navigation, rather than
    /// everything reading as one undifferentiated color.
    static let numberAccent = Color(red: 0.757, green: 0.475, blue: 0.239)

    /// Warm gold — used for the trajectory chart's "healthy" line color, so the
    /// app's flagship chart doesn't just look like more of the same teal.
    static let chartHealthy = Color(red: 0.788, green: 0.639, blue: 0.204)

    static let buttonGradient = LinearGradient(
        colors: [primaryLight, primaryDark],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: Fonts

    static func headline(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }

    static func headlineItalic(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .semibold, design: .serif).italic()
    }
}

// MARK: - Full-screen background with a soft top-right glow

struct OttyBackgroundView: View {
    var body: some View {
        ZStack {
            OttyTheme.backgroundGradient
            RadialGradient(
                colors: [Color.white.opacity(0.75), Color.white.opacity(0)],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 650
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Reusable view modifiers

extension View {
    /// The rounded, soft-shadowed off-white card used throughout Otty. Always fills
    /// the available width first, so short content (e.g. an empty-state message)
    /// doesn't cause the card to shrink to hug it.
    func ottyCard(padding: CGFloat = OttyTheme.cardPadding) -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(OttyTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.05), radius: 14, x: 0, y: 6)
    }

    /// The pale sage gradient background, with a soft top-right glow, used on every full screen.
    func ottyBackground() -> some View {
        self.background(OttyBackgroundView())
    }

    /// Small uppercase, letter-spaced label (e.g. "NEST EGG", "HOUSEHOLD").
    func ottyEyebrow() -> some View {
        self
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.1)
            .textCase(.uppercase)
            .foregroundStyle(OttyTheme.textSecondary)
    }

    /// The pill-shaped, thin-bordered text field style used in inline "add" forms.
    func ottyPillField() -> some View {
        self
            .foregroundStyle(OttyTheme.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(OttyTheme.cardBackground)
            .overlay(
                Capsule().stroke(OttyTheme.primary.opacity(0.35), lineWidth: 1)
            )
            .clipShape(Capsule())
    }

    /// Adds a "Done" button directly above the keyboard, scoped to whatever field is
    /// actually focused — so the button right above the keyboard always confirms the
    /// current field, rather than a global navigation control (like the wizard's
    /// Next button) that happens to be sitting nearby.
    func ottyKeyboardDoneButton() -> some View {
        self.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .foregroundStyle(OttyTheme.primary)
                .fontWeight(.semibold)
            }
        }
    }
}

// MARK: - Primary pill button

struct OttyPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(OttyTheme.buttonGradient)
            .clipShape(Capsule())
            .shadow(color: OttyTheme.primary.opacity(0.3), radius: 10, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == OttyPrimaryButtonStyle {
    static var ottyPrimary: OttyPrimaryButtonStyle { OttyPrimaryButtonStyle() }
}

/// A secondary outlined pill button (e.g. "Cancel" next to a primary "Add source").
struct OttySecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(OttyTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(OttyTheme.cardBackground)
            .overlay(
                Capsule().stroke(Color.black.opacity(0.12), lineWidth: 1)
            )
            .clipShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == OttySecondaryButtonStyle {
    static var ottySecondary: OttySecondaryButtonStyle { OttySecondaryButtonStyle() }
}
