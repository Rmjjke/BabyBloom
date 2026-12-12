import XCTest
@testable import BabyBloom

/// Whether Premium is known: unknown on a first launch, the last answer this
/// phone received until the store answers, then the store's answer, which is
/// kept for the next launch, a lapse included.
@MainActor
final class PremiumKnownTests: XCTestCase {

    private var suiteName = ""
    private var answers: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "PremiumKnownTests.\(UUID().uuidString)"
        answers = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        answers.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testAFirstLaunchKnowsNothingBeforeTheAnswer() {
        XCTAssertNil(SubscriptionManager(answers: answers).knownPremium)
    }

    func testALaterLaunchUsesTheLastAnswerUntilTheStoreAnswers() {
        answers.set(true, forKey: SubscriptionManager.lastAnswerKey)
        XCTAssertEqual(SubscriptionManager(answers: answers).knownPremium, true)
        answers.set(false, forKey: SubscriptionManager.lastAnswerKey)
        XCTAssertEqual(SubscriptionManager(answers: answers).knownPremium, false)
    }

    /// The test host holds no subscription, so the store's answer is "not
    /// entitled": it wins over a mirror that said Premium, and is mirrored.
    func testTheStoresAnswerWinsAndIsKeptLikeALapse() async {
        answers.set(true, forKey: SubscriptionManager.lastAnswerKey)
        let store = SubscriptionManager(answers: answers)
        await store.refreshEntitlements()
        XCTAssertTrue(store.hasResolvedEntitlements)
        XCTAssertEqual(store.knownPremium, false)
        XCTAssertEqual(answers.object(forKey: SubscriptionManager.lastAnswerKey) as? Bool, false)
        XCTAssertEqual(SubscriptionManager(answers: answers).knownPremium, false, "the next launch reads it")
    }

    /// The release is compiled off in the test host: nothing of 1.6's is
    /// drawn, whatever is known.
    func testWithTheReleaseOffNoPremiumPartIsDrawn() {
        answers.set(true, forKey: SubscriptionManager.lastAnswerKey)
        XCTAssertFalse(ReleaseFlag.rhythm.isOn)
        XCTAssertFalse(SubscriptionManager(answers: answers).showsRhythmPremium)
        answers.set(false, forKey: SubscriptionManager.lastAnswerKey)
        XCTAssertNil(SubscriptionManager(answers: answers).rhythmPremium, "and no lock in its place")
    }
}

extension SubscriptionManager {
    /// A store whose last answer lives in a suite of the tests' own, emptied
    /// on each call: a purchase in one test must not leave the host's
    /// standard defaults saying Premium to the next.
    static func forTests() -> SubscriptionManager {
        let name = "BabyBloomTests.storeAnswers"
        let answers = UserDefaults(suiteName: name)!
        answers.removePersistentDomain(forName: name)
        return SubscriptionManager(answers: answers)
    }
}
