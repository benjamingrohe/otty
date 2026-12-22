import Foundation
import SwiftUI

/// Where the person lives. Decides the currency, the tax rules, the public pension and how
/// the private pension account behaves. United States is the original model; Spain is the
/// first European country (most testers live there).
///
/// Spain, simplified on purpose (planning, not tax advice):
/// - IRPF general scale (state + standard regional half, 19%–47%) with the €5,550 personal
///   allowance. Each partner is taxed on their own, approximated as half the household income each.
/// - Savings income (fund gains) at about 21%, the middle of the 19%–30% savings scale.
/// - Selling your main home: treated as tax-free (true from 65, or when the money buys another home).
/// - Pensión pública: monthly amount paid 14 times a year, from the ordinary age (67), fully taxed.
/// - Plan de pensiones: no lock and no penalty. Money older than 10 years can be taken out since 2025,
///   and the rest at retirement; withdrawals are taxed as income.
nonisolated enum Country: String, Codable, CaseIterable, Identifiable {
    case unitedStates = "United States"
    case spain = "Spain"

    var id: String { rawValue }

    var flag: String { self == .spain ? "🇪🇸" : "🇺🇸" }
    var currencyCode: String { self == .spain ? "EUR" : "USD" }
    var currencySymbol: String { self == .spain ? "€" : "$" }

    var publicPensionName: String { self == .spain ? "Pensión pública" : "Social Security" }
    var retirementAccountName: String { self == .spain ? "Plan de pensiones" : "401(k)/IRA" }
    var retirementAccountShortName: String { self == .spain ? "plan de pensiones" : "401(k)" }

    /// Age from which the private pension account can be used without a penalty. 0 = no lock.
    var retirementAccountUnlockAge: Int { self == .spain ? 0 : 60 }
    var earlyWithdrawalPenaltyRate: Double { self == .spain ? 0 : 0.10 }

    var capitalGainsRate: Double { self == .spain ? 0.21 : 0.15 }
    /// Gain on selling the main home that is not taxed.
    func homeSaleExclusion(isMarried: Bool) -> Double {
        switch self {
        case .unitedStates: return isMarried ? 500_000 : 250_000
        case .spain: return .infinity
        }
    }

    /// Share of the public pension that is taxed as income.
    var publicPensionTaxablePortion: Double? { self == .spain ? 1.0 : nil }
    /// Monthly payments per year: Spain pays two extra (June and November).
    var publicPensionPaymentsPerYear: Double { self == .spain ? 14 : 12 }
}

/// The currency the app shows money in. Set from the profile's country whenever the profile
/// changes, so every formatter can read it without passing the profile around.
nonisolated enum AppCurrency {
    nonisolated(unsafe) static var country: Country = .unitedStates
    static var code: String { country.currencyCode }
    static var symbol: String { country.currencySymbol }

    /// Whether the phone's region writes the symbol before the amount ("€100") or after ("100 €").
    static var symbolComesFirst: Bool {
        guard let first = 1.formatted(.currency(code: code)).first(where: { !$0.isWhitespace }) else { return true }
        return !first.isNumber
    }

    /// Adds the symbol to an amount that is already formatted, on the side the phone's region uses.
    static func withSymbol(_ amount: String) -> String {
        symbolComesFirst ? symbol + amount : amount + "\u{00A0}" + symbol
    }
}

/// "Where do you live?": currency, tax and pension rules follow from it.
struct CountryPicker: View {
    @Bindable var viewModel: ProfileViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where do you live?").ottyEyebrow()
            OttySegmentedToggle(
                selection: $viewModel.profile.country,
                options: Country.allCases.map { ($0, "\($0.flag) \($0.rawValue)") }
            )
            Text(viewModel.profile.country == .spain
                 ? "Euros, IRPF tax, the pensión pública and your plan de pensiones."
                 : "Dollars, US federal tax, Social Security and your 401(k)/IRA.")
                .font(.system(size: 13))
                .foregroundStyle(OttyTheme.textSecondary)
        }
    }
}

/// Me → Country & currency.
struct CountrySettingsView: View {
    @Bindable var viewModel: ProfileViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CountryPicker(viewModel: viewModel)
                    .ottyCard()
                Text("Amounts you entered stay the same numbers; only the currency and the rules change. Check your pension and accounts after switching.")
                    .font(.system(size: 13))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .padding(.horizontal, 4)
            }
            .padding(20)
        }
        .background(OttyBackgroundView())
        .navigationTitle("Country & currency")
        .onChange(of: viewModel.profile.country) { _, _ in
            viewModel.notifyDataChanged()
            viewModel.save()
        }
    }
}
