import SwiftUI
import Charts

/// A liquidity-focused affordability check, in two stages: entry, then a
/// result screen showing exactly what impact the purchase has on projected
/// liquidity — not just a today snapshot, but a 24-month forward projection
/// comparing the trajectory with and without it. Deliberately NOT a
/// long-term plan question (that's the What-If Explorer); this is about
/// near-term cash actually running dry.
struct AffordabilityCheckView: View {
    @Bindable var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss

    private enum Stage {
        case entry
        case result
    }

    @State private var stage: Stage = .entry
    @State private var label: String = ""
    @State private var purchaseAmount: Double = 0
    @State private var hasOngoingCost: Bool = false
    @State private var ongoingMonthlyCost: Double = 0
    @State private var result: AffordabilityCalculator.Result? = nil

    var body: some View {
        Group {
            switch stage {
            case .entry:
                entryView
            case .result:
                if let result {
                    resultView(result)
                }
            }
        }
        .ottyBackground()
        .navigationTitle("Afford it?")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(stage == .result)
        .toolbar {
            if stage == .result {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        withAnimation { stage = .entry }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(OttyTheme.primary)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
        }
    }

    // MARK: - Entry stage

    private var entryView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Can I afford this?")
                    .font(OttyTheme.headline(28))
                    .foregroundStyle(OttyTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("A quick liquidity check, not your long-term plan — this looks at whether you have the cash now AND over the next 2 years, without breaching your safety floors. For \"does this affect my 40-year plan,\" try What-If Scenarios instead.")
                    .font(.system(size: 14))
                    .foregroundStyle(OttyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 16) {
                    Text("What are you considering?").ottyEyebrow()

                    TextField("e.g. New car, Japan trip", text: $label)
                        .font(.system(size: 16))
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .background(OttyTheme.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(OttyTheme.textSecondary.opacity(0.2), lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Purchase amount")
                            .font(.subheadline.bold())
                            .foregroundStyle(OttyTheme.textPrimary)
                        LiveCurrencyField(placeholder: "0", value: $purchaseAmount)
                            .font(.system(size: 28, weight: .bold, design: .serif))
                            .foregroundStyle(OttyTheme.numberAccent)
                    }

                    Divider()

                    Toggle("This has an ongoing monthly cost", isOn: $hasOngoingCost.animation())
                        .tint(OttyTheme.primary)
                        .foregroundStyle(OttyTheme.textPrimary)

                    if hasOngoingCost {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Monthly cost")
                                .font(.subheadline.bold())
                                .foregroundStyle(OttyTheme.textPrimary)
                            LiveCurrencyField(placeholder: "0", value: $ongoingMonthlyCost)
                                .font(.system(size: 20, weight: .bold, design: .serif))
                                .foregroundStyle(OttyTheme.numberAccent)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .ottyCard()

                Button {
                    result = AffordabilityCalculator.evaluate(
                        profile: viewModel.profile,
                        monthlyIncomeEstimate: viewModel.monthlyIncomeEstimate,
                        monthlyBudget: viewModel.monthlyBudget,
                        purchaseAmount: purchaseAmount,
                        hasOngoingCost: hasOngoingCost,
                        ongoingMonthlyCost: ongoingMonthlyCost
                    )
                    withAnimation { stage = .result }
                } label: {
                    Text("Check affordability")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.ottyPrimary)
                .disabled(purchaseAmount <= 0)
            }
            .padding()
        }
    }

    // MARK: - Result stage

    private func resultView(_ result: AffordabilityCalculator.Result) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                verdictCard(result)
                trajectoryCard(result)
                numbersCard(result)

                if !result.canAfford {
                    suggestionsCard(result)
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private func verdictCard(_ result: AffordabilityCalculator.Result) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Circle()
                    .fill(result.canAfford ? OttyTheme.primary : OttyTheme.warning)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: result.canAfford ? "checkmark" : "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.canAfford ? "Yes, you can afford this" : "Not comfortably, right now")
                        .font(.system(size: 18, weight: .bold, design: .serif))
                        .foregroundStyle(OttyTheme.textPrimary)
                    if !label.isEmpty {
                        Text(label)
                            .font(.caption)
                            .foregroundStyle(OttyTheme.textSecondary)
                    }
                }
            }
            Text(verdictExplanation(result))
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private func verdictExplanation(_ result: AffordabilityCalculator.Result) -> String {
        if result.breachesFloorImmediately {
            return "This purchase alone exceeds what you have available above your safety floor today."
        }
        if let months = result.monthsUntilFloorBreach {
            return "Based on your current income and spending, this would leave you below your safety floor in about \(months) month\(months == 1 ? "" : "s")."
        }
        return "Even projecting your current income and spending forward \(result.projectionHorizonMonths) months, this stays comfortably above your safety floor."
    }

    @ViewBuilder
    private func trajectoryCard(_ result: AffordabilityCalculator.Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Impact on your liquidity").ottyEyebrow()
            Text("Projected savings + checking over the next \(result.projectionHorizonMonths) months, with and without this purchase.")
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Chart {
                ForEach(result.trajectory) { point in
                    LineMark(
                        x: .value("Month", point.monthsFromNow),
                        y: .value("Balance", point.withoutPurchase),
                        series: .value("Series", "Without")
                    )
                    .foregroundStyle(.black)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [5, 3]))
                    .interpolationMethod(.catmullRom)
                }
                ForEach(result.trajectory) { point in
                    LineMark(
                        x: .value("Month", point.monthsFromNow),
                        y: .value("Balance", point.withPurchase),
                        series: .value("Series", "With")
                    )
                    .foregroundStyle(OttyTheme.numberAccent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.catmullRom)
                }
                RuleMark(y: .value("Floor", result.combinedFloor))
                    .foregroundStyle(OttyTheme.warning.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .frame(height: 200)
            // Explicit domain — without this, Swift Charts' auto-inference
            // can produce a distorted scale if any value swings unexpectedly
            // (learned the hard way elsewhere in this app).
            .chartYScale(domain: yDomain(result))
            .chartXScale(domain: 0...result.projectionHorizonMonths)
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount, format: .currency(code: AppCurrency.code).notation(.compactName))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: 6)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let month = value.as(Int.self) {
                            Text("\(month)mo")
                        }
                    }
                }
            }

            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    dashedSwatch(color: .black)
                    Text("Without this").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
                HStack(spacing: 4) {
                    dashedSwatch(color: OttyTheme.numberAccent, solid: true)
                    Text("With this").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
                HStack(spacing: 4) {
                    dashedSwatch(color: OttyTheme.warning.opacity(0.6))
                    Text("Your floor").font(.caption).foregroundStyle(OttyTheme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    private func yDomain(_ result: AffordabilityCalculator.Result) -> ClosedRange<Double> {
        let allValues = result.trajectory.flatMap { [$0.withPurchase, $0.withoutPurchase] } + [result.combinedFloor]
        let minVal = min(allValues.min() ?? 0, 0)
        let maxVal = max(allValues.max() ?? 1, minVal + 1)
        let padding = (maxVal - minVal) * 0.1
        return (minVal - padding)...(maxVal + padding)
    }

    @ViewBuilder
    private func dashedSwatch(color: Color, solid: Bool = false) -> some View {
        if solid {
            RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 12, height: 2.5)
        } else {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1.25))
                path.addLine(to: CGPoint(x: 12, y: 1.25))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 2.5]))
            .frame(width: 12, height: 2.5)
        }
    }

    @ViewBuilder
    private func numbersCard(_ result: AffordabilityCalculator.Result) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The numbers").ottyEyebrow()
            detailRow(label: "Available above your floor today", value: result.availableLiquidityToday, isGood: !result.breachesFloorImmediately)
            detailRow(label: "Monthly cash flow today", value: result.monthlyCashFlowBefore, isGood: result.monthlyCashFlowBefore >= 0)
            if hasOngoingCost {
                detailRow(label: "Monthly cash flow with this", value: result.monthlyCashFlowAfter, isGood: result.monthlyCashFlowAfter >= 0)
            }

            if result.cashFlowAlreadyNegative {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.warning)
                        .padding(.top, 2)
                    Text("Your monthly cash flow is already negative, independent of this purchase — your liquidity would be declining regardless.")
                        .font(.caption)
                        .foregroundStyle(OttyTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    @ViewBuilder
    private func suggestionsCard(_ result: AffordabilityCalculator.Result) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What you can do instead").ottyEyebrow()

            suggestionRow(icon: "arrow.down.circle", text: "The most you could put toward this without dipping below your floor within \(result.projectionHorizonMonths) months is \(result.maxAffordableWithinHorizon.formatted(.currency(code: AppCurrency.code).precision(.fractionLength(0)))).")

            if result.hasBrokerageAssets {
                suggestionRow(icon: "chart.line.uptrend.xyaxis", text: "You could also consider selling some brokerage investments — just keep in mind any capital gains tax that would apply.")
            }

            if result.cashFlowAlreadyNegative {
                suggestionRow(icon: "exclamationmark.triangle", text: "Since your monthly cash flow is already negative, addressing that would help regardless of this specific purchase.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ottyCard()
    }

    @ViewBuilder
    private func detailRow(label: String, value: Double, isGood: Bool) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
            Spacer()
            Text(value, format: .currency(code: AppCurrency.code).precision(.fractionLength(0)))
                .font(.caption.bold())
                .foregroundStyle(isGood ? OttyTheme.primary : OttyTheme.warning)
        }
    }

    @ViewBuilder
    private func suggestionRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(OttyTheme.primary)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .foregroundStyle(OttyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
