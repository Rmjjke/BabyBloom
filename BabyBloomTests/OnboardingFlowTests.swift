import XCTest
import SwiftUI
import SwiftData
@testable import BabyBloom

/// The flow's shape: ten pages in a fixed order, the schedule page after
/// Birth and the widgets page last, and nothing in onboarding that needs the
/// store.
@MainActor
final class OnboardingFlowTests: XCTestCase {

    private let accessibility = HostedAccessibility()

    override func tearDown() {
        accessibility.close()
        super.tearDown()
    }

    func testTheFlowIsTenPagesEndingOnTheWidgets() {
        XCTAssertEqual(OnboardingStep.flow(), [
            .welcome, .name, .birth, .schedule, .feeding, .growth,
            .fact, .growthShowcase, .notifications, .widgets,
        ])
        XCTAssertNil(OnboardingStep.widgets.next(), "a page after the widgets page")
    }

    /// Walking forward from the welcome page visits every page of the flow
    /// once, and walking back retraces it.
    func testNextAndBackWalkEveryPageOnce() {
        let flow = OnboardingStep.flow()
        var walked: [OnboardingStep] = [.welcome]
        while let next = walked.last?.next() { walked.append(next) }
        XCTAssertEqual(walked, flow)
        var back: [OnboardingStep] = [.widgets]
        while let previous = back.last?.previous() { back.append(previous) }
        XCTAssertEqual(back, flow.reversed())
        XCTAssertEqual(OnboardingStep.birth.next(), .schedule)
        XCTAssertEqual(OnboardingStep.feeding.previous(), .schedule)
    }

    /// Five question pages: the bar starts low and no step is longer than
    /// 0.28, so the first answers feel quick.
    func testTheBarFrontLoadsTheQuestions() {
        let quiz = OnboardingStep.flow().filter(\.isQuiz).map { $0.quizProgress() }
        XCTAssertEqual(quiz, [0.18, 0.40, 0.62, 0.82, 1.0])
        let steps = zip([0] + quiz, quiz).map { $1 - $0 }
        XCTAssertLessThanOrEqual(steps.max() ?? 1, 0.28 + 1e-9)
        XCTAssertTrue(OnboardingStep.schedule.isQuiz, "the schedule page has the bar and Next")
    }

    /// Every page, opened through the flow's own switch with no
    /// `SubscriptionManager` in the environment: a page that read it would stop
    /// the test process here, so no page of onboarding can load products, show
    /// a price or wait on an entitlement.
    func testEveryPageRunsWithoutTheStore() throws {
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        LocalizationManager.shared.setLanguage(.en)
        for step in OnboardingStep.flow() {
            let view = OnboardingView(onComplete: {}, startingAt: step)
            let root = try accessibility.host(view.modelContainer(container), size: CGSize(width: 390, height: 844))
            // The pages spring in from zero opacity after a 0.1 s delay.
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            let elements = accessibility.elements(root)
            let says: (String) -> Bool = { key in elements.contains { $0.label.contains(key.l) } }
            let context = "\(step): \(elements)"
            XCTAssertFalse(elements.isEmpty, context)
            switch step {
            case .welcome:
                XCTAssertTrue(says("button.start"), context)
                XCTAssertTrue(says("onboarding.plan.promise_title") && says("onboarding.plan.promise_note"), context)
            case .schedule:
                // The pickers read as the system's time pickers here; the
                // preview's rows are the page's own words.
                XCTAssertTrue(says("onboarding.plan.schedule_title") && says("schedule.preview_title")
                              && says("onboarding.plan.first_nap") && says("sleep.type.night"), context)
            case .notifications:
                XCTAssertTrue(says("onboarding.plan.notify_b1"), context)
            case .widgets:
                XCTAssertTrue(says("onboarding.plan.widget_cta"), "no finishing button on \(context)")
                XCTAssertTrue(says("onboarding.plan.free_list"), context)
            default:
                break
            }
            accessibility.close()
        }
    }
}
