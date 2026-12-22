import SwiftUI
import UIKit

struct SettingsView: View {
    @Bindable var viewModel: ProfileViewModel
    @State private var showingPermissionDeniedAlert = false
    @State private var showingEnabledToast = false
    @State private var showingTestSentToast = false

    private var savingsFloorBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.liquiditySettings.savingsFloor },
            set: { viewModel.profile.liquiditySettings.savingsFloor = max($0, 0) }
        )
    }

    private var checkingFloorBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.liquiditySettings.checkingFloor },
            set: { viewModel.profile.liquiditySettings.checkingFloor = max($0, 0) }
        )
    }

    private var inflationInt: Binding<Int> {
        Binding(
            get: { Int(viewModel.profile.spending.annualInflationRate * 100) },
            set: { viewModel.profile.spending.annualInflationRate = Double($0) / 100 }
        )
    }

    private var socialSecurityTaxablePercentInt: Binding<Int> {
        Binding(
            get: { Int(viewModel.profile.incomeTaxSettings.socialSecurityTaxablePortion * 100) },
            set: { viewModel.profile.incomeTaxSettings.socialSecurityTaxablePortion = Double(min(max($0, 0), 100)) / 100 }
        )
    }

    private var slowGoReductionBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.spending.phases.slowGoReductionPercent },
            set: { viewModel.profile.spending.phases.slowGoReductionPercent = min(max($0, 0), 100) }
        )
    }

    private var noGoReductionBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.spending.phases.noGoReductionPercent },
            set: { viewModel.profile.spending.phases.noGoReductionPercent = min(max($0, 0), 100) }
        )
    }

    private var healthcareBumpBinding: Binding<Double> {
        Binding(
            get: { viewModel.profile.spending.phases.lateLifeHealthcareBumpPercent },
            set: { viewModel.profile.spending.phases.lateLifeHealthcareBumpPercent = max($0, 0) }
        )
    }

    private func floorField(_ label: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(OttyTheme.textPrimary)
            LiveCurrencyField(placeholder: "0", value: value)
                .ottyPillField()
                .accessibilityLabel(label)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Liquidity safety floors").ottyEyebrow()

                    floorField("Keep in savings", value: savingsFloorBinding)
                    floorField("Keep in checking", value: checkingFloorBinding)

                    Text("The plan will never draw your Savings or Checking balances below these amounts, to keep some cash on hand at all times.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Notifications").ottyEyebrow()
                    Toggle("Monthly check-in reminders", isOn: notificationsBinding)
                        .tint(OttyTheme.primary)
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text("A reminder on the 1st of each month to review your spending and balances.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)

                    Divider()

                    Button {
                        sendTestNotification()
                    } label: {
                        Label("Send test notification", systemImage: "bell.badge")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(OttyTheme.primary)
                    Text("Fires a one-time test about 5 seconds from now, separate from your scheduled reminder — a quick way to confirm notifications are actually working on this device.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Peer comparison").ottyEyebrow()
                    Toggle("Show how you compare", isOn: $viewModel.showPeerComparison)
                        .tint(OttyTheme.primary)
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text("Adds a card on Home comparing your total assets and 401(k)/IRA balance against published national statistics for your age group. Off by default — these are broad population figures, not personalized targets, and comparison isn't for everyone.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Income tax").ottyEyebrow()
                    Toggle("Apply income tax", isOn: $viewModel.profile.incomeTaxSettings.applyIncomeTax)
                        .tint(OttyTheme.primary)
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text("When on, salary and pension income are taxed using the same progressive federal brackets already used for retirement withdrawals, rather than treated as tax-free.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)

                    if viewModel.profile.incomeTaxSettings.applyIncomeTax {
                        Divider()
                        OttyPillStepper(label: "Social Security taxable portion", value: socialSecurityTaxablePercentInt, range: 0...100)
                        Text("The real IRS rule depends on a \"combined income\" test that can land anywhere from 0% to 85% taxable — 85% is a reasonable default for most retirees with other income, but adjust if you know your situation differs.")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
                .ottyCard()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Advanced spending").ottyEyebrow()
                    OttyPillStepper(label: "Inflation rate", value: inflationInt, range: 0...10)
                    Text("3% is a reasonable long-term default. Applies to variable spending and any fixed expense marked to keep pace with inflation.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Model a retirement spending curve", isOn: $viewModel.profile.spending.phases.useSpendingCurve)
                        .tint(OttyTheme.primary)
                        .foregroundStyle(OttyTheme.textPrimary)
                    Text("Spending often declines mid-retirement, then rises late in life for healthcare.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
                .ottyCard()

                if viewModel.profile.spending.phases.useSpendingCurve {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Phase ages").ottyEyebrow()
                        OttyPillStepper(
                            label: "Go-Go ends at age",
                            value: $viewModel.profile.spending.phases.slowGoStartAge,
                            range: 50...105
                        )
                        .onChange(of: viewModel.profile.spending.phases.slowGoStartAge) { _, newValue in
                            if viewModel.profile.spending.phases.noGoStartAge < newValue {
                                viewModel.profile.spending.phases.noGoStartAge = newValue
                            }
                        }
                        Divider()
                        OttyPillStepper(
                            label: "Slow-Go ends at age",
                            value: $viewModel.profile.spending.phases.noGoStartAge,
                            range: viewModel.profile.spending.phases.slowGoStartAge...110
                        )
                    }
                    .ottyCard()

                    VStack(alignment: .leading, spacing: 14) {
                        Text("Spending reduction").ottyEyebrow()
                        HStack {
                            Text("Slow-Go reduction").foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            ClearablePercentField(placeholder: "15", value: slowGoReductionBinding, decimals: 0)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 50)
                            Text("%").foregroundStyle(OttyTheme.textSecondary)
                        }
                        Divider()
                        HStack {
                            Text("No-Go reduction").foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            ClearablePercentField(placeholder: "30", value: noGoReductionBinding, decimals: 0)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 50)
                            Text("%").foregroundStyle(OttyTheme.textSecondary)
                        }
                        Text("How much lower spending is (vs. the inflation-adjusted baseline) during each phase.")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .ottyCard()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Late-life healthcare bump").foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            ClearablePercentField(placeholder: "0", value: healthcareBumpBinding, decimals: 0)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 50)
                            Text("%").foregroundStyle(OttyTheme.textSecondary)
                        }
                        Text("Optional: adds this back on top of the No-Go reduction for rising healthcare costs late in life. Leave at 0 to skip.")
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                    .ottyCard()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Legal").ottyEyebrow()
                    NavigationLink {
                        LegalDocumentView(
                            title: "Privacy Policy",
                            url: URL(string: "https://gist.githubusercontent.com/benjamingrohe/63054dfbb24c0de369915c9d3d4f16b2/raw/fa5c6056ee7c3ae9d6a02e7dfb562cef3707b3bc/gistfile1.txt")!
                        )
                    } label: {
                        HStack {
                            Text("Privacy Policy")
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                        }
                    }
                    Divider()
                    NavigationLink {
                        LegalDocumentView(
                            title: "Terms of Service",
                            url: URL(string: "https://gist.githubusercontent.com/benjamingrohe/662ac6568fe45ad0f0a32092b88d1404/raw/e12ac97329919bcab67933b411911690976e3f2b/gistfile1.txt")!
                        )
                    } label: {
                        HStack {
                            Text("Terms of Service")
                                .foregroundStyle(OttyTheme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                        }
                    }
                }
                .ottyCard()
            }
            .padding(20)
        }
        .ottyBackground()
        .tint(OttyTheme.primary)
        .navigationTitle("Settings")
        .onDisappear {
            viewModel.save()
        }
        .overlay(alignment: .top) {
            if showingEnabledToast || showingTestSentToast {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white)
                    Text(showingEnabledToast ? "Reminders enabled" : "Test notification sent — check in ~5s")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(OttyTheme.primary)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert("Notifications Disabled", isPresented: $showingPermissionDeniedAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Notifications are turned off for Otty in iOS Settings. Enable them there to get monthly check-in reminders.")
        }
    }

    /// Checks the ACTUAL system authorization status first, not just the app's
    /// own checkInNotificationsEnabled flag — the two can drift out of sync if
    /// permission was revoked via the iOS Settings app directly, and a test
    /// notification sent while genuinely unauthorized would just silently
    /// never arrive, which defeats the point of a test button.
    private func sendTestNotification() {
        NotificationManager.shared.checkAuthorizationStatus { authorized in
            if authorized {
                NotificationManager.shared.sendTestNotification()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                    showingTestSentToast = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                    withAnimation(.easeOut(duration: 0.25)) {
                        showingTestSentToast = false
                    }
                }
            } else {
                showingPermissionDeniedAlert = true
            }
        }
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { viewModel.checkInNotificationsEnabled },
            set: { newValue in
                if newValue {
                    NotificationManager.shared.requestAuthorization { granted in
                        if granted {
                            viewModel.checkInNotificationsEnabled = true
                            NotificationManager.shared.scheduleMonthlyReminder()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                                showingEnabledToast = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    showingEnabledToast = false
                                }
                            }
                        } else {
                            viewModel.checkInNotificationsEnabled = false
                            showingPermissionDeniedAlert = true
                        }
                        viewModel.save()
                    }
                } else {
                    viewModel.checkInNotificationsEnabled = false
                    NotificationManager.shared.cancelMonthlyReminder()
                    viewModel.save()
                }
            }
        )
    }
}
