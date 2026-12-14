import SwiftUI

/// A row with a label, the current value, and a pill-shaped −/+ control —
/// replaces plain SwiftUI Stepper for the "About your household" style fields.
struct OttyPillStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(OttyTheme.textPrimary)
            Spacer()
            Text("\(value)")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(OttyTheme.textPrimary)
                .padding(.trailing, 4)
            HStack(spacing: 0) {
                Button {
                    if value > range.lowerBound { value -= 1 }
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 34, height: 30)
                }
                Divider().frame(height: 16)
                Button {
                    if value < range.upperBound { value += 1 }
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 34, height: 30)
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(OttyTheme.primary)
            .overlay(
                Capsule().stroke(OttyTheme.primary.opacity(0.25), lineWidth: 1)
            )
            .clipShape(Capsule())
        }
    }
}

/// A row of short rounded segments showing wizard progress, replacing a single bar.
struct OttyStepProgressBar: View {
    let totalSteps: Int
    let currentStep: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<totalSteps, id: \.self) { i in
                Capsule()
                    .fill(i <= currentStep ? OttyTheme.primary : OttyTheme.primary.opacity(0.15))
                    .frame(height: 4)
            }
        }
    }
}

/// A custom two-option segmented toggle: a grey pill track with a floating white
/// selected pill (soft shadow) — replaces the native iOS segmented control.
struct OttySegmentedToggle<Option: Hashable>: View {
    @Binding var selection: Option
    let options: [(value: Option, label: String)]

    @Namespace private var animation

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Text(option.label)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isSelected ? OttyTheme.primary : OttyTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.white)
                                .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
                                .matchedGeometryEffect(id: "selection", in: animation)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            selection = option.value
                        }
                    }
            }
        }
        .padding(4)
        .background(OttyTheme.trackBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
