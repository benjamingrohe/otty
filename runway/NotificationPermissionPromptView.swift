import SwiftUI

/// Shown once, at the very end of first-time onboarding — after the person has
/// seen their plan, not before, since permission asks land better once someone
/// has experienced real value rather than as a cold ask. Leads with the benefit
/// before the system dialog fires, so declining OUR ask doesn't burn the
/// one-shot system permission — they can still enable it later via Settings.
struct NotificationPermissionPromptView: View {
    @Bindable var viewModel: ProfileViewModel
    var onContinue: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "bell.badge.fill")
                .font(.system(size: 56))
                .foregroundStyle(OttyTheme.primary)

            VStack(spacing: 10) {
                Text("Stay on track")
                    .font(OttyTheme.headline(28))
                    .foregroundStyle(OttyTheme.textPrimary)
                Text("Allow notifications so Otty can send you a monthly check-in reminder — a quick nudge to make sure you're still on track to reach your goal.")
                    .font(.system(size: 15))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()
            Spacer()

            VStack(spacing: 12) {
                Button {
                    NotificationManager.shared.requestAuthorization { granted in
                        if granted {
                            viewModel.checkInNotificationsEnabled = true
                            NotificationManager.shared.scheduleMonthlyReminder()
                        }
                        onContinue()
                    }
                } label: {
                    Text("Enable Reminders")
                }
                .buttonStyle(.ottyPrimary)

                Button {
                    onContinue()
                } label: {
                    Text("Not Now")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ottyBackground()
    }
}
