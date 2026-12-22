import SwiftUI

struct HouseholdStepView: View {
    @Bindable var viewModel: ProfileViewModel
    @FocusState private var focusedPersonID: UUID?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    CountryPicker(viewModel: viewModel)
                        .ottyCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Household").ottyEyebrow()
                        OttySegmentedToggle(
                            selection: Binding(
                                get: { viewModel.profile.household.type },
                                set: { setHouseholdType($0) }
                            ),
                            options: HouseholdType.allCases.map { ($0, $0.rawValue) }
                        )
                    }
                    .ottyCard()

                    if viewModel.profile.household.type == .couple {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Relationship").ottyEyebrow()
                            Picker("Status", selection: Binding(
                                get: { viewModel.profile.household.relationshipStatus ?? .married },
                                set: { viewModel.profile.household.relationshipStatus = $0 }
                            )) {
                                ForEach(RelationshipStatus.allCases) { status in
                                    Text(status.rawValue).tag(status)
                                }
                            }
                            .tint(OttyTheme.primary)
                        }
                        .ottyCard()
                    }

                    ForEach($viewModel.profile.household.people) { $person in
                        PersonCardView(
                            person: $person,
                            label: viewModel.profile.household.type == .couple ? "Person" : "About you",
                            focusedPersonID: $focusedPersonID
                        )
                        .id(person.id)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
            }
            .onChange(of: focusedPersonID) { _, newValue in
                guard let id = newValue else { return }
                // Delayed so the keyboard's own appearance animation is already
                // underway — scrolling immediately calculates "center" against the
                // viewport BEFORE the keyboard shrinks it, so the field ends up
                // wrong once the keyboard finishes animating in.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
    }

    private func setHouseholdType(_ type: HouseholdType) {
        guard type != viewModel.profile.household.type else { return }
        viewModel.profile.household.setType(type)
        // A keyboard left open from editing the first person's name could otherwise hide the
        // partner's card beneath it, with no focus change to trigger the scroll-into-view above.
        focusedPersonID = nil
    }
}

/// One person's card — its own subview so the name field can own local state for
/// "clear on tap" behavior, and participate in focus-driven scroll-into-view.
private struct PersonCardView: View {
    @Binding var person: Person
    let label: String
    var focusedPersonID: FocusState<UUID?>.Binding

    @State private var nameText: String = ""
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label).ottyEyebrow()
            TextField("Name", text: $nameText)
                .foregroundStyle(OttyTheme.textPrimary)
                .font(.system(size: 16, weight: .medium))
                .focused($isNameFocused)
                .onAppear {
                    nameText = person.name
                }
                .onChange(of: isNameFocused) { _, focused in
                    if focused {
                        nameText = ""
                        focusedPersonID.wrappedValue = person.id
                    } else {
                        // If they tapped away without typing anything, restore the
                        // original name instead of leaving it blank.
                        if nameText.isEmpty {
                            nameText = person.name
                        } else {
                            person.name = nameText
                        }
                    }
                }
            Divider()
            OttyPillStepper(label: "Current age", value: $person.currentAge, range: 18...100)
                .onChange(of: person.currentAge) { _, newAge in
                    if person.lifeExpectancy < newAge {
                        person.lifeExpectancy = newAge
                    }
                }
            Divider()
            OttyPillStepper(label: "Life expectancy", value: $person.lifeExpectancy, range: person.currentAge...110)
        }
        .ottyCard()
    }
}
