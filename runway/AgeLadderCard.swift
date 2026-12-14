import SwiftUI

/// "Not sure yet": shows how the plan looks at a handful of ages. Tapping an age makes it the target.
struct AgeLadderCard: View {
    let ladder: RetirementLadder
    let onPick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How your plan looks at different ages").ottyEyebrow()

            ForEach(ladder.rungs) { rung in
                Button { onPick(rung.age) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: icon(rung))
                            .font(.system(size: 16))
                            .foregroundStyle(color(rung))
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(rung.age <= ladder.currentAge ? "Now" : "Age \(rung.age)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(OttyTheme.textPrimary)
                                if rung.isEarliest {
                                    Text("Earliest")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(OttyTheme.primary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(OttyTheme.primary.opacity(0.12)))
                                }
                            }
                            Text(detail(rung))
                                .font(.system(size: 12))
                                .foregroundStyle(OttyTheme.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if rung.id != ladder.rungs.last?.id { Divider() }
            }

            // Skip the note when the "gap" is simply the point where every age
            // runs out: the rows already say that, and "separate from when
            // you stop" would be wrong.
            if let gap = ladder.earlierGapAge,
               !ladder.rungs.allSatisfy({ $0.verdict == .fails && ($0.runOutAge ?? Int.max) <= gap }) {
                Text("Separate from when you stop: your plan has a gap around age \(gap) either way. See \"What you can do\" in Insights.")
                    .font(.system(size: 12))
                    .foregroundStyle(OttyTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Tap an age to make it your target.")
                .font(.system(size: 12))
                .foregroundStyle(OttyTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private func icon(_ rung: RetirementLadder.Rung) -> String {
        switch rung.verdict {
        case .works: return "checkmark.circle.fill"
        case .thin: return "exclamationmark.circle.fill"
        case .fails: return "xmark.circle.fill"
        }
    }

    private func color(_ rung: RetirementLadder.Rung) -> Color {
        switch rung.verdict {
        case .works: return OttyTheme.primary
        case .thin: return OttyTheme.warning
        case .fails: return OttyTheme.textSecondary.opacity(0.6)
        }
    }

    private func detail(_ rung: RetirementLadder.Rung) -> String {
        switch rung.verdict {
        case .works:
            if (rung.cushionYears ?? 0) > plentyOfSpareYears { return "Works — plenty to spare" }
            return "Works — about \(spareText(rung.cushionYears)) to spare"
        case .thin:
            return "Works, but only just — about \(spareText(rung.cushionYears)) to spare"
        case .fails:
            if let runOut = rung.runOutAge { return "Money runs out around \(runOut)" }
            if let tight = rung.firstShortfallAge { return "Money gets tight around \(tight)" }
            return "Doesn't work yet"
        }
    }

    private func spareText(_ years: Double?) -> String {
        let value = years ?? 0
        if value >= 1 {
            let rounded = (value * 2).rounded() / 2          // nearest half year
            return rounded == rounded.rounded() ? "\(Int(rounded)) year\(rounded == 1 ? "" : "s")" : String(format: "%.1f years", rounded)
        }
        let months = Int((value * 12).rounded(.down))
        return months < 1 ? "no spending" : "\(months) month\(months == 1 ? "" : "s") of spending"
    }
}

/// Above this many years of spending to spare, an exact count ("42.5 years")
/// reads as false precision; say "plenty to spare" instead.
let plentyOfSpareYears: Double = 10

/// "As soon as I can": one line under the status card saying how comfortable the earliest age is.
struct EarliestMarginNote: View {
    let rung: RetirementLadder.Rung

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: rung.verdict == .thin ? "exclamationmark.triangle" : "checkmark.circle")
                .font(.system(size: 13))
                .foregroundStyle(rung.verdict == .thin ? OttyTheme.warning : OttyTheme.primary)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private var text: String {
        let years = rung.cushionYears ?? 0
        if rung.verdict == .thin {
            return "At the earliest age there's little room for error — less than a year of spending to spare. A few more working years would add a cushion."
        }
        if years > plentyOfSpareYears {
            return "At the earliest age you'd still have plenty to spare — more than \(Int(plentyOfSpareYears)) years of spending."
        }
        let rounded = (years * 2).rounded() / 2
        return "At the earliest age you'd still have about \(rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)) years of spending to spare."
    }
}
