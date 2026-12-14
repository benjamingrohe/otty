import SwiftUI

/// Step 1 of the life-events flow: pick a pre-built template (or a fully
/// custom event), then customize its monetary impact before it's added to
/// the timeline. This view only creates NEW events — editing an
/// already-placed one goes straight to LifeEventCustomizeView instead,
/// skipping this picker entirely.
struct LifeEventTemplatePickerView: View {
    @Bindable var viewModel: ProfileViewModel
    var onEventCreated: (LifeEvent) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedTemplate: LifeEventTemplateType?

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    /// Templates that only make sense given what's actually true about the
    /// person's household or assets are hidden rather than shown and
    /// immediately confusing — Kid's College with no kids, or selling real
    /// estate with none entered.
    private var availableTemplates: [LifeEventTemplateType] {
        LifeEventTemplateType.allCases.filter { template in
            switch template {
            case .kidsCollege:
                return viewModel.profile.household.hasChildren
            case .sellRealEstate:
                return viewModel.profile.assets.contains { $0.category == .realEstate }
            default:
                return true
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Pick from common life events, or create your own.")
                        .font(.system(size: 13))
                        .foregroundStyle(OttyTheme.textSecondary)

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(availableTemplates) { template in
                            templateCard(template)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("What's ahead?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(item: $selectedTemplate) { template in
                LifeEventCustomizeView(template: template, viewModel: viewModel) { newEvent in
                    onEventCreated(newEvent)
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private func templateCard(_ template: LifeEventTemplateType) -> some View {
        let isCustom = template == .custom
        Button {
            selectedTemplate = template
        } label: {
            VStack(spacing: 6) {
                Text(template.defaultIcon)
                    .font(.system(size: 24))
                Text(template.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isCustom ? OttyTheme.primary : OttyTheme.textPrimary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(OttyTheme.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isCustom ? OttyTheme.primary : Color(.separator),
                        style: StrokeStyle(lineWidth: 1.5, dash: isCustom ? [5, 4] : [])
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
