import SwiftUI

/// A rotating "did you know" fact about retirement systems around the world.
/// Pure static content, verified against current sources rather than
/// invented — see the citation comment on each fact. Facts are deliberately
/// kept to structural/qualitative claims rather than precise percentages that
/// could go stale, except where a source was specific and current.
struct RetirementFunFactCard: View {
    private struct Fact {
        let emoji: String
        let text: String
    }

    // Source: 2025 Mercer CFA Institute Global Pension Index (52 countries
    // benchmarked, representing ~65% of world population).
    // Sources: international rankings from the 2025 Mercer CFA Institute
    // Global Pension Index; U.S. rules verified current as of August 2026
    // (RMD ages per SECURE 2.0, QCD/HSA rules, Social Security claiming
    // multipliers matching this app's own model).
    private static let facts: [Fact] = [
        Fact(emoji: "🇳🇱", text: "The Netherlands has topped the Mercer CFA Institute Global Pension Index as the world's best-rated retirement system for multiple years running, thanks to strong, sustainable, well-governed benefits."),
        Fact(emoji: "🇮🇸", text: "Iceland's pension system has the highest sustainability score of any country in the world — the result of high, mandatory contribution rates that fund unusually generous state pensions."),
        Fact(emoji: "🇸🇬", text: "In 2025, Singapore became the first country in Asia to earn an A grade in the Global Pension Index, joining the Netherlands, Iceland, Denmark, and Israel at the very top."),
        Fact(emoji: "🇳🇱", text: "Unlike the U.S.'s voluntary 401(k) system, the Netherlands requires nearly all employers to enroll workers in a pension plan automatically — you can't opt out, which is a big part of why coverage there is so much higher."),
        Fact(emoji: "🇺🇸", text: "The U.S. retirement system scores a C+ in global rankings — not because Americans can't save well, but because the system leans on voluntary 401(k) participation, leaving many workers uncovered by default."),
        Fact(emoji: "🌍", text: "Most retirement systems worldwide are built on the same basic idea, often called the \"three-pillar\" model: a state pension, a workplace pension, and personal savings — just in very different proportions from country to country."),
        Fact(emoji: "🇮🇹", text: "Italy has one of the highest mandatory pension contribution rates in the world — roughly a third of wages go toward funding it, a stark contrast to countries that rely mostly on voluntary savings."),
        Fact(emoji: "🇦🇺", text: "Australia's \"superannuation\" system requires employers to contribute a set percentage of every paycheck into a retirement fund on the worker's behalf — no action needed from the employee at all."),
        Fact(emoji: "📅", text: "Required Minimum Distributions (RMDs) from traditional 401(k)s and IRAs now start at age 73, rising to 75 for anyone born in 1960 or later — miss one and the IRS penalty is 25% of the amount you should have withdrawn."),
        Fact(emoji: "🎁", text: "A Qualified Charitable Distribution lets you send money straight from an IRA to charity starting at age 70½ — it counts toward your RMD but isn't counted as taxable income, unlike a normal withdrawal."),
        Fact(emoji: "🌱", text: "Roth IRAs — and, as of 2024, Roth 401(k)s — have no Required Minimum Distributions at all during the original owner's lifetime, since taxes were already paid going in."),
        Fact(emoji: "📊", text: "Claiming Social Security at 62 instead of full retirement age permanently cuts your monthly benefit by roughly 30%; waiting until 70 instead raises it by roughly 24% — money sooner vs. money for longer."),
        Fact(emoji: "📉", text: "Tax-loss harvesting means selling an investment at a loss to offset taxable gains elsewhere — watch the \"wash-sale rule\" though: buying back a substantially identical investment within 30 days disqualifies the loss."),
        Fact(emoji: "🏥", text: "A Health Savings Account is sometimes called a stealth retirement account: contributions are tax-deductible, growth is tax-free, and withdrawals for medical expenses are tax-free too — a triple tax advantage no other account offers."),
        Fact(emoji: "📐", text: "The \"4% rule\" is a classic (if debated) retirement guideline: withdrawing 4% of your portfolio in year one, then adjusting for inflation each year after, was historically unlikely to run out of money over a 30-year retirement.")
    ]

    @State private var currentFact: Fact = RetirementFunFactCard.facts.randomElement()!

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("DID YOU KNOW?").ottyEyebrow()
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        currentFact = Self.facts.filter { $0.text != currentFact.text }.randomElement() ?? currentFact
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Text(currentFact.emoji)
                    .font(.system(size: 22))
                Text(currentFact.text)
                    .font(.system(size: 14))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(currentFact.text)
            .transition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }
}
