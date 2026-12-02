import XCTest
import SwiftUI
import SwiftData
@testable import BabyBloom

/// The flow's shape: nine pages in a fixed order without the day plan, ten
/// with its schedule page after Birth, the widgets page last either way, and
/// nothing in onboarding that needs the store.
@MainActor
final class OnboardingFlowTests: XCTestCase {

    private let accessibility = HostedAccessibility()

    override func tearDown() {
        accessibility.close()
        super.tearDown()
    }

    private static let nine: [OnboardingStep] = [
        .welcome, .name, .birth, .feeding, .growth,
        .fact, .growthShowcase, .notifications, .widgets,
    ]

    func testTheFlowIsNinePagesWithoutTheDayPlanAndTenWithIt() {
        XCTAssertEqual(OnboardingStep.flow(dayPlanOn: false), Self.nine)
        XCTAssertEqual(OnboardingStep.flow(dayPlanOn: true), [
            .welcome, .name, .birth, .schedule, .feeding, .growth,
            .fact, .growthShowcase, .notifications, .widgets,
        ])
        for dayPlanOn in [false, true] {
            XCTAssertNil(OnboardingStep.widgets.next(dayPlanOn: dayPlanOn), "a page after the widgets page")
        }
    }

    /// Walking forward from the welcome page visits every page of the flow
    /// once, and walking back retraces it.
    func testNextAndBackWalkEveryPageOnce() {
        for dayPlanOn in [false, true] {
            let flow = OnboardingStep.flow(dayPlanOn: dayPlanOn)
            var walked: [OnboardingStep] = [.welcome]
            while let next = walked.last?.next(dayPlanOn: dayPlanOn) { walked.append(next) }
            XCTAssertEqual(walked, flow, "day plan \(dayPlanOn)")
            var back: [OnboardingStep] = [.widgets]
            while let previous = back.last?.previous(dayPlanOn: dayPlanOn) { back.append(previous) }
            XCTAssertEqual(back, flow.reversed(), "day plan \(dayPlanOn)")
        }
        XCTAssertEqual(OnboardingStep.birth.next(dayPlanOn: false), .feeding)
        XCTAssertEqual(OnboardingStep.feeding.previous(dayPlanOn: false), .birth)
    }

    /// Five question pages with the day plan: the bar starts lower than the
    /// four-page bar's 0.22, and no step is longer than its longest, 0.28.
    func testTheBarFrontLoadsBothFlows() {
        let quiz: (Bool) -> [Double] = { on in
            OnboardingStep.flow(dayPlanOn: on).filter(\.isQuiz).map { $0.quizProgress(dayPlanOn: on) }
        }
        XCTAssertEqual(quiz(false), [0.22, 0.50, 0.78, 1.0])
        XCTAssertEqual(quiz(true), [0.18, 0.40, 0.62, 0.82, 1.0])
        let steps = zip([0] + quiz(true), quiz(true)).map { $1 - $0 }
        XCTAssertLessThanOrEqual(steps.max() ?? 1, 0.28 + 1e-9)
        XCTAssertTrue(OnboardingStep.schedule.isQuiz, "the schedule page has the bar and Next")
    }

    /// Every page, opened through the flow's own switch with no
    /// `SubscriptionManager` in the environment: a page that read it would stop
    /// the test process here, so no page of onboarding can load products, show
    /// a price or wait on an entitlement. With the day plan, no page says
    /// Premium either, and the pages whose words changed read the new ones.
    func testEveryPageRunsWithoutTheStore() throws {
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        LocalizationManager.shared.setLanguage(.en)
        for dayPlanOn in [false, true] {
            for step in OnboardingStep.flow(dayPlanOn: dayPlanOn) {
                let view = OnboardingView(onComplete: {}, startingAt: step, dayPlanOn: dayPlanOn)
                let root = try accessibility.host(view.modelContainer(container), size: CGSize(width: 390, height: 844))
                // The pages spring in from zero opacity after a 0.1 s delay.
                RunLoop.main.run(until: Date().addingTimeInterval(1))
                let elements = accessibility.elements(root)
                let says: (String) -> Bool = { key in elements.contains { $0.label.contains(key.l) } }
                let context = "\(step), day plan \(dayPlanOn): \(elements)"
                XCTAssertFalse(elements.isEmpty, context)
                if dayPlanOn {
                    XCTAssertFalse(says("onboarding.widget.premium_label") || says("onboarding.widget.premium_list"),
                                   "Premium on \(context)")
                }
                switch step {
                case .welcome:
                    XCTAssertTrue(says("button.start"), context)
                    XCTAssertEqual(says("onboarding.plan.promise_title"), dayPlanOn, context)
                    XCTAssertEqual(says("onboarding.plan.promise_note"), dayPlanOn, context)
                case .schedule:
                    // The pickers read as the system's time pickers here; the
                    // preview's rows are the page's own words.
                    XCTAssertTrue(says("onboarding.plan.schedule_title") && says("schedule.preview_title")
                                  && says("onboarding.plan.first_nap") && says("sleep.type.night"), context)
                case .notifications:
                    XCTAssertEqual(says("onboarding.plan.notify_b1"), dayPlanOn, context)
                    XCTAssertEqual(says("onboarding.notify.b1"), !dayPlanOn, context)
                case .widgets:
                    XCTAssertTrue(says(dayPlanOn ? "onboarding.plan.widget_cta" : "onboarding.widget.cta"),
                                  "no finishing button on \(context)")
                    XCTAssertTrue(says(dayPlanOn ? "onboarding.plan.free_list" : "onboarding.widget.free_list"), context)
                    XCTAssertEqual(says("onboarding.widget.premium_label"), !dayPlanOn, context)
                default:
                    break
                }
                accessibility.close()
            }
        }
    }
}
