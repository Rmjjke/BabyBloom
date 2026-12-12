import XCTest
import SwiftUI
@testable import BabyBloom

/// The identifiers the e2e flows find controls by, read from the hosted
/// accessibility tree as Maestro reads it.
@MainActor
final class AutomationIdentifierTests: XCTestCase {

    private let accessibility = HostedAccessibility()
    private let screen = CGSize(width: 390, height: 844)

    override func tearDown() {
        accessibility.close()
        LocalizationManager.shared.setLanguage(.en)
        super.tearDown()
    }

    private func identifiers<V: View>(_ view: V) throws -> [String] {
        let root = try accessibility.host(view, size: screen)
        return accessibility.elements(root, automation: true).map(\.identifier)
    }

    /// Every page after Welcome draws the one shared back button: two stand for all.
    func testTheOnboardingBackButtonHasItsIdentifier() throws {
        XCTAssertTrue(try identifiers(NamePage(name: .constant("Mia"), onBack: {})).contains("onboarding.back"))
        XCTAssertTrue(try identifiers(FeedingPage(feedingType: .constant(.breast), babyName: "Mia", onBack: {}))
            .contains("onboarding.back"))
    }

    /// Premium opens the screen, free opens the paywall: one identifier for both.
    func testTheExportRowHasItsIdentifierInBothStates() throws {
        for premium in [true, false] {
            let ids = try identifiers(NavigationStack { List { SettingsExportRow(isPremium: premium) {} } })
            XCTAssertTrue(ids.contains("settings.export"), "premium \(premium): \(ids)")
            accessibility.close()
        }
    }
}
