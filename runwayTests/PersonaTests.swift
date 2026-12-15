import XCTest
@testable import runway

/// The test personas load and land in the Home state their story depends on. Only the states that
/// shouldn't move with planned engine fixes are pinned here; when a fix changes one on purpose,
/// update the expectation in the same change.
final class PersonaTests: XCTestCase {

    private let year = Calendar.current.component(.year, from: Date())

    private func state(_ persona: OttyPersona) -> PlanStateSummary {
        let profile = persona.profile(currentYear: year)
        let result = ProjectionEngine.project(profile: profile)
        let earliest = RetirementAgeCalculator.summarize(profile: profile, result: result, currentYear: year).retirementAge
        return PlanStateCalculator.summarize(profile: profile, currentYear: year, earliestAge: earliest)
    }

    func testEveryPersonaProducesAPlan() {
        for persona in OttyPersona.allCases {
            let profile = persona.profile(currentYear: year)
            XCTAssertFalse(profile.household.people.isEmpty, persona.rawValue)
            XCTAssertFalse(ProjectionEngine.project(profile: profile).yearByYear.isEmpty, persona.rawValue)
        }
    }

    func testBenjaminIsComfortable() {
        XCTAssertEqual(state(.benjamin).state, .comfortable)
    }

    func testBenjaminThinBridgeHasAGapHisHomeCanCover() {
        let summary = state(.benjaminThinBridge)
        XCTAssertEqual(summary.state, .bridgeableGap)
        XCTAssertEqual(summary.gap?.hasHome, true)
    }

    func testMarcusAndJenAreComfortableAtTheirTarget() {
        let summary = state(.marcusJen)
        XCTAssertEqual(summary.state, .comfortable)
        XCTAssertEqual(summary.framing, .target(64))
    }
}
