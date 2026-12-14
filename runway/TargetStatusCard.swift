import SwiftUI

// MARK: - Home card for someone with a retirement-age target
//
// Answers "will I be OK at <age>?" in years against the target:
//   ahead        → "You're set for 67." + the earlier age that also works
//   on target    → "You're set for 67." (amber when the margin is thin)
//   behind       → "67 is 3 years early." + the age that does work
//   not reachable → "67 doesn't work yet."

struct TargetStatusCard: View {
    let summary: RetirementTargetSummary
    let onChangeTarget: () -> Void

    @State private var tiltShine = TiltShineManager()

    private enum Tone { case green, amber, red }

    private var tone: Tone {
        switch summary.state {
        case .ahead: return .green
        case .onTarget: return summary.isThinMargin ? .amber : .green
        case .behind: return .amber
        case .notReachable: return .red
        }
    }

    private var gradientColors: [Color] {
        switch tone {
        case .green: return [Color(red: 0.290, green: 0.478, blue: 0.408), Color(red: 0.110, green: 0.200, blue: 0.169)]
        case .amber: return [Color(red: 0.612, green: 0.478, blue: 0.243), Color(red: 0.290, green: 0.157, blue: 0.078)]
        case .red: return [Color(red: 0.545, green: 0.267, blue: 0.216), Color(red: 0.239, green: 0.114, blue: 0.090)]
        }
    }

    private var accent: Color {
        switch tone {
        case .green: return Color(red: 0.722, green: 0.863, blue: 0.773)
        case .amber: return Color(red: 0.984, green: 0.812, blue: 0.494)
        case .red: return Color(red: 0.953, green: 0.686, blue: 0.651)
        }
    }

    private var label: String {
        switch summary.state {
        case .ahead: return "AHEAD OF TARGET"
        case .onTarget: return summary.isThinMargin ? "THIN MARGIN" : "ON TARGET"
        case .behind: return "BEHIND TARGET"
        case .notReachable: return "NOT YET REACHABLE"
        }
    }

    private func years(_ n: Int) -> String { "\(n) year\(n == 1 ? "" : "s")" }

    private var headline: String {
        switch summary.state {
        case .ahead, .onTarget:
            return summary.targetAge <= summary.currentAge ? "You're set to stop now." : "You're set for \(summary.targetAge)."
        case .behind:
            return "\(summary.targetAge) is \(years(-summary.gapYears)) early."
        case .notReachable:
            return "\(summary.targetAge) doesn't work yet."
        }
    }

    private var subline: String {
        switch summary.state {
        case .ahead:
            let earliest = summary.supportedAge ?? summary.targetAge
            return earliest <= summary.currentAge
                ? "Your plan supports stopping today — \(years(summary.gapYears)) sooner than your target."
                : "Your plan supports stopping as early as \(earliest) — \(years(summary.gapYears)) sooner."
        case .onTarget:
            if summary.isThinMargin {
                return "It works, but with \(cushionText) to spare. A weak market year could change that."
            }
            return "Your savings and income cover your spending through \(summary.lifeExpectancyAge)."
        case .behind:
            return "Your plan supports stopping at \(summary.supportedAge ?? summary.targetAge)."
        case .notReachable:
            if let runOut = summary.runOutAgeAtTarget {
                return "Stopping at \(summary.targetAge), your money would run out around \(runOut). No age works with the plan as it stands."
            }
            return "No age works with the plan as it stands."
        }
    }

    private var cushionText: String {
        let months = Int(((summary.cushionYears ?? 0) * 12).rounded(.down))
        if months < 1 { return "almost nothing" }
        return months == 1 ? "about a month of spending" : "about \(months) months of spending"
    }

    /// The dashed note under the line: what happens in the gap between the target and the supported age.
    private var gapNote: String? {
        if let earlier = summary.earlierGapAge {
            let separate = "Separate from when you stop: your plan has a gap around age \(earlier) either way."
            if (summary.state == .behind || summary.state == .notReachable), let own = ownGapNote {
                return own + " " + separate
            }
            return separate
        }
        return ownGapNote
    }

    private var ownGapNote: String? {
        guard summary.state == .behind || summary.state == .notReachable else { return nil }
        if let runOut = summary.runOutAgeAtTarget, summary.state == .behind {
            return "If you stop at \(summary.targetAge), money would run out around \(runOut)."
        }
        if let tight = summary.firstShortfallAgeAtTarget, summary.runOutAgeAtTarget == nil {
            return "If you stop at \(summary.targetAge), money gets tight around \(tight) before it recovers."
        }
        return nil
    }

    // MARK: Levers and stress check

    private func dollars(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    /// What would make the target work, in the same unit they'd think in.
    private var leversBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("WHAT WOULD GET YOU TO \(summary.targetAge)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .tracking(0.5)
            if let cut = summary.monthlySpendingCut {
                leverRow(icon: "arrow.down.circle", text: "Spend \(dollars(cut))/mo less")
            }
            if let extra = summary.extraAnnualIncome {
                leverRow(icon: "plus.circle", text: "Earn \(dollars(extra))/yr more until \(summary.targetAge)")
            }
            if summary.state == .behind, let age = summary.supportedAge {
                leverRow(icon: "calendar", text: "Or work until \(age) as planned")
            }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(.white.opacity(0.15)).frame(height: 1)
        }
    }

    private func leverRow(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(accent)
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
        }
    }

    private func stressRow(holds: Bool) -> some View {
        let points = Int(RetirementTargetSummary.stressPoints)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: holds ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.system(size: 13))
                .foregroundStyle(holds ? accent : Color(red: 0.984, green: 0.812, blue: 0.494))
            Text(holds
                 ? "Still holds if returns run \(points) points lower."
                 : "Holds as planned, but not if returns run \(points) points lower.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                HStack(spacing: 6) {
                    Circle().fill(accent).frame(width: 8, height: 8)
                    Text(label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .tracking(0.5)
                }
                Spacer()
                Button(action: onChangeTarget) {
                    Text("Target \(summary.targetAge)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .overlay(Capsule().strokeBorder(.white.opacity(0.4), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change target retirement age, currently \(summary.targetAge)")
            }

            Text(headline)
                .font(.system(size: 30, weight: .bold, design: .serif))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            Text(subline)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)

            if summary.state != .notReachable {
                AgeLine(summary: summary, accent: accent)
                    .padding(.top, 4)
            }

            if summary.hasLevers && (summary.state == .behind || summary.state == .notReachable) {
                leversBlock
            }

            if let holds = summary.holdsWithLowerReturns {
                stressRow(holds: holds)
            }

            if let gapNote {
                HStack(alignment: .top, spacing: 8) {
                    RoundedRectangle(cornerRadius: 1)
                        .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .foregroundStyle(accent.opacity(0.8))
                        .frame(width: 2)
                    Text(gapNote)
                        .font(.system(size: 12))
                        .foregroundStyle(accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(
                    colors: [.white.opacity(0.22), .white.opacity(0)],
                    center: UnitPoint(x: 0.85 + tiltShine.xOffset * 0.55, y: -0.1 + tiltShine.yOffset * 0.55),
                    startRadius: 0,
                    endRadius: 280
                )
                .animation(.easeOut(duration: 0.15), value: tiltShine.xOffset)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onAppear { tiltShine.start() }
        .onDisappear { tiltShine.stop() }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Number line: target vs. the age the plan supports

private struct AgeLine: View {
    let summary: RetirementTargetSummary
    let accent: Color

    private var supported: Int { summary.supportedAge ?? summary.targetAge }
    private var lower: Int { min(summary.currentAge, supported, summary.targetAge) }
    private var upper: Int { max(summary.targetAge, supported) }

    private func fraction(_ age: Int) -> CGFloat {
        let span = max(upper - lower, 1)
        return CGFloat(age - lower) / CGFloat(span)
    }

    var body: some View {
        let showsSupported = supported != summary.targetAge
        VStack(spacing: 6) {
            GeometryReader { geo in
                let inset: CGFloat = 8
                let width = geo.size.width - inset * 2
                let targetX = inset + width * fraction(summary.targetAge)
                let supportedX = inset + width * fraction(supported)
                let midY = geo.size.height / 2

                ZStack(alignment: .topLeading) {
                    // The base line.
                    Capsule()
                        .fill(.white.opacity(0.18))
                        .frame(width: geo.size.width, height: 3)
                        .position(x: geo.size.width / 2, y: midY)

                    // The span between the two ages: solid when ahead (room to spare),
                    // dashed when behind (years still to cover).
                    if showsSupported {
                        let leftX = min(targetX, supportedX)
                        let rightX = max(targetX, supportedX)
                        if summary.state == .behind {
                            Path { p in
                                p.move(to: CGPoint(x: leftX, y: midY))
                                p.addLine(to: CGPoint(x: rightX, y: midY))
                            }
                            .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 6]))
                        } else {
                            Capsule()
                                .fill(accent)
                                .frame(width: max(rightX - leftX, 3), height: 3)
                                .position(x: (leftX + rightX) / 2, y: midY)
                        }
                    }

                    // Target: hollow ring.
                    Circle()
                        .strokeBorder(.white, lineWidth: 2)
                        .background(Circle().fill(.clear))
                        .frame(width: 16, height: 16)
                        .position(x: targetX, y: midY)

                    // Supported age: solid dot.
                    if showsSupported {
                        Circle()
                            .fill(accent)
                            .frame(width: 14, height: 14)
                            .position(x: supportedX, y: midY)
                    }
                }
            }
            .frame(height: 20)

            HStack {
                labels
            }
        }
    }

    /// Labels sit under the line in age order, so they never need to be placed against the markers.
    @ViewBuilder
    private var labels: some View {
        let showsSupported = supported != summary.targetAge
        if !showsSupported {
            Text("Target \(summary.targetAge)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
        } else if supported < summary.targetAge {
            labelItem("Plan works from \(supported)", color: accent)
            Spacer()
            labelItem("Target \(summary.targetAge)", color: .white.opacity(0.8))
        } else {
            labelItem("Target \(summary.targetAge)", color: .white.opacity(0.8))
            Spacer()
            labelItem("Plan works from \(supported)", color: accent)
        }
    }

    private func labelItem(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
    }
}

// MARK: - One-time prompt for people who haven't answered yet

/// Shown on Home to anyone who set up the app before the retirement-timing question existed. Asked
/// once: either they answer, or "Not now" records "not sure yet" so it never comes back.
struct RetirementTimingPromptCard: View {
    let onAnswer: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ONE QUICK QUESTION").ottyEyebrow()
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
