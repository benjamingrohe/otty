import SwiftUI

// MARK: - One-time prompt for people who haven't answered yet

/// Shown on Home to anyone who set up the app before the retirement-timing question existed. Asked
/// once: either they answer, or "Not now" records "not sure yet" so it never comes back.
struct RetirementTimingPromptCard: View {
    let onAnswer: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("One quick question").ottyEyebrow()
            Text("When do you want to stop working?")
                .font(.system(size: 20, weight: .bold, design: .serif))
                .foregroundStyle(OttyTheme.textPrimary)
            Text("If you have an age in mind, Otty can tell you whether your plan works for it.")
                .font(.system(size: 14))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button(action: onAnswer) {
                    Text("Answer")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(OttyTheme.primary))
                }
                .buttonStyle(.plain)
                Button(action: onDismiss) {
                    Text("Not now")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(OttyTheme.textSecondary)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}

// MARK: - Sheet: change the target

struct RetirementTimingSheet: View {
    @Bindable var viewModel: ProfileViewModel
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                RetirementTimingEditor(viewModel: viewModel)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
            }
            .ottyBackground()
            .navigationTitle("Retirement timing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .presentationDetents([.large])
    }
}
