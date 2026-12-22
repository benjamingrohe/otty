import SwiftUI

/// A currency text field that:
/// - Clears to blank when tapped while the value is 0 (instead of requiring the
///   person to manually delete a "0" first).
/// - Shows comma grouping live as digits are typed, not just after losing focus.
struct LiveCurrencyField: View {
    let placeholder: String
    @Binding var value: Double
    /// When true, tapping the field always clears it to blank, even if
    /// value is non-zero — for fields pre-filled with a suggested starting
    /// amount (e.g. an existing value offered as a "replace with" default)
    /// that's meant to be overwritten wholesale, not edited incrementally.
    /// Defaults to false, preserving the original "clear only when value
    /// is 0" behavior everywhere else.
    var alwaysClearOnFocus: Bool = false

    @FocusState private var isFocused: Bool
    @State private var text: String = ""

    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        // Groups thousands the way the phone's region does, like every other amount in the app.
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return f
    }()

    var body: some View {
        HStack(spacing: 2) {
            if AppCurrency.symbolComesFirst { symbol }
            TextField(placeholder, text: $text)
                .keyboardType(.numberPad)
                .focused($isFocused)
                .foregroundStyle(OttyTheme.textPrimary)
            if !AppCurrency.symbolComesFirst { symbol }
        }
        .onAppear { syncFromValue() }
        .onChange(of: value) { _, _ in
            if !isFocused { syncFromValue() }
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                if alwaysClearOnFocus || value == 0 { text = "" }
            } else {
                commit()
            }
        }
        .onChange(of: text) { _, newText in
            let digitsOnly = newText.filter { $0.isNumber }
            guard !digitsOnly.isEmpty else {
                value = 0
                return
            }
            let number = Double(digitsOnly) ?? 0
            value = number
            if let formatted = Self.formatter.string(from: NSNumber(value: number)), formatted != newText {
                text = formatted
            }
        }
    }

    private var symbol: some View {
        Text(AppCurrency.symbol).foregroundStyle(.secondary)
    }

    private func syncFromValue() {
        text = value == 0 ? "" : (Self.formatter.string(from: NSNumber(value: value)) ?? "")
    }

    private func commit() {
        let digitsOnly = text.filter { $0.isNumber }
        value = Double(digitsOnly) ?? 0
        syncFromValue()
    }
}

/// Reads and writes percentages the way people type them: "5.5" and "5,5" are the same number,
/// whichever one the phone's keyboard offers.
nonisolated enum PercentInput {
    static func parse(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }

    static func format(_ value: Double, decimals: Int, locale: Locale = .current) -> String {
        String(format: "%.\(decimals)f", locale: locale, value)
    }
}

/// A percentage text field (decimals allowed) that clears to blank when tapped
/// while the value is 0, so typing doesn't require deleting a placeholder first.
struct ClearablePercentField: View {
    let placeholder: String
    @Binding var value: Double
    var decimals: Int = 1

    @FocusState private var isFocused: Bool
    @State private var text: String = ""

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.decimalPad)
            .focused($isFocused)
            .foregroundStyle(OttyTheme.textPrimary)
            .onAppear { syncFromValue() }
            .onChange(of: value) { _, _ in
                if !isFocused { syncFromValue() }
            }
            .onChange(of: isFocused) { _, focused in
                if focused {
                    text = ""
                } else {
                    commit()
                }
            }
            .onChange(of: text) { _, newText in
                let filtered = newText.filter { $0.isNumber || $0 == "." || $0 == "," }
                if filtered != newText { text = filtered }
                // Only update the bound value once there's an actual number typed —
                // clearing the field for editing shouldn't immediately zero out the
                // real value in case the person taps away without typing anything.
                if !filtered.isEmpty {
                    value = PercentInput.parse(filtered) ?? value
                }
            }
    }

    private func syncFromValue() {
        text = value == 0 ? "" : PercentInput.format(value, decimals: decimals)
    }

    private func commit() {
        if !text.isEmpty {
            value = PercentInput.parse(text) ?? value
        }
        syncFromValue()
    }
}

/// One signed monetary amount for the life-event customization form — a
/// label, an increase/decrease toggle, and a magnitude field, combined
/// into a single signed Double. LiveCurrencyField only accepts positive
/// magnitudes (its keyboard has no minus key), so sign is captured
/// separately here rather than asking the person to type one.
struct SignedMonthlyAmountRow: View {
    let label: String
    let unitSuffix: String   // e.g. "/mo" or "" for a one-time amount
    @Binding var value: Double   // the real, signed value this row edits

    @State private var magnitude: Double = 0
    @State private var isIncrease: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(OttyTheme.textPrimary)
            HStack(spacing: 10) {
                Picker("", selection: $isIncrease) {
                    Text("+").tag(true)
                    Text("−").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 86)

                LiveCurrencyField(placeholder: "0", value: $magnitude)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                if !unitSuffix.isEmpty {
                    Text(unitSuffix)
                        .font(.system(size: 12))
                        .foregroundStyle(OttyTheme.textSecondary)
                }
            }
        }
        .onAppear {
            magnitude = abs(value)
            isIncrease = value >= 0
        }
        .onChange(of: magnitude) { _, _ in updateValue() }
        .onChange(of: isIncrease) { _, _ in updateValue() }
    }

    private func updateValue() {
        value = isIncrease ? magnitude : -magnitude
    }
}
