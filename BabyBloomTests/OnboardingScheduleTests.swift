import SwiftData
import XCTest
@testable import BabyBloom

/// The schedule page of the day plan's onboarding: what holds Next, what a new
/// birth date does to the times, what is stored with the baby, and the Home
/// card the parent lands on.
@MainActor
final class OnboardingScheduleTests: XCTestCase {

    private var suite: UserDefaults!
    private var suiteName = ""
    private var container: ModelContainer!
    private var savedAfterChange: (@MainActor () -> Void)!

    override func setUp() async throws {
        suiteName = "OnboardingScheduleTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        savedAfterChange = TimerActions.afterChange
        TimerActions.afterChange = {}
        container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
        suite.removePersistentDomain(forName: suiteName)
        container = nil
    }

    private func build(schedule: SleepScheduleEdit.Saved?, birthDate: Date = Date()) -> Baby {
        OnboardingBabyBuilder.build(name: "Mia", birthDate: birthDate, gender: .female, feedingType: .breast,
                                    measurements: nil, gestationalWeeks: nil, schedule: schedule).baby
    }

    // MARK: Next

    /// At 36 months 9:30 to 19:30 (the picker's stop for 18:30) is 45 min short of the day the plan needs:
    /// the times are held, Next waits, and the one-tap fix lets it go.
    func testATimeThatDoesNotFitHoldsNextUntilTheFix() throws {
        var edit = SleepScheduleEdit(saved: .init(), ageMonths: 36)
        XCTAssertTrue(OnboardingView.scheduleFits(edit), "the age's defaults fit")
        edit.set(.wake, to: 570)
        edit.set(.bedtime, to: 1110)
        XCTAssertFalse(OnboardingView.scheduleFits(edit))
        let fix = try XCTUnwrap(edit.misfit?.fixBedtimeMinutes)
        edit.applyFix(bedtime: fix)
        XCTAssertTrue(OnboardingView.scheduleFits(edit))
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 570, bedtimeMinutes: fix, napCount: nil))
    }

    /// Past the table there is no fit check, so nothing holds Next.
    func testPastTheTableNothingHoldsNext() {
        var edit = SleepScheduleEdit(saved: .init(), ageMonths: SleepUsualTable.lastMonth + 1)
        edit.set(.bedtime, to: SleepScheduleLimits.latestBedtime)
        XCTAssertNil(edit.row)
        XCTAssertTrue(OnboardingView.scheduleFits(edit))
        XCTAssertTrue(edit.plan.isNightOnly)
    }

    // MARK: A new birth date

    /// Back on Birth for another date: the time the parent changed stays, the
    /// one they did not takes the new age's default.
    func testANewAgeKeepsTheParentsTimeAndMovesTheDefault() throws {
        let young = try XCTUnwrap(SleepUsualTable.row(month: 1))
        let older = try XCTUnwrap(SleepUsualTable.row(month: 12))
        XCTAssertNotEqual(young.defaultBedtime, older.defaultBedtime, "pick two ages with other bedtimes")
        var edit = SleepScheduleEdit(saved: .init(), ageMonths: 1)
        let wake = edit.shown.wakeMinutes + 15
        edit.set(.wake, to: wake)
        XCTAssertEqual(edit.saved.wakeMinutes, wake)
        let bedtimeBefore = edit.shown.bedtimeMinutes

        edit.ageMonths = 12
        edit.settle()
        XCTAssertEqual(edit.shown.wakeMinutes, wake, "the parent's time")
        XCTAssertNil(edit.saved.bedtimeMinutes, "the default is still nobody's")
        XCTAssertEqual(edit.shown.bedtimeMinutes, older.defaultBedtime, "the new age's default")
        XCTAssertNotEqual(edit.shown.bedtimeMinutes, bedtimeBefore)
    }

    // MARK: Saving

    /// Only the parent's times are stored; a default stays unset, so it keeps
    /// following the age, and the nap count stays Auto.
    func testTheBabyGetsOnlyTheParentsTimes() {
        let parents = build(schedule: .init(wakeMinutes: 420, bedtimeMinutes: nil, napCount: nil))
        XCTAssertEqual(parents.sleepWakeMinutes, 420)
        XCTAssertNil(parents.sleepBedtimeMinutes)
        XCTAssertNil(parents.sleepNapCountManual)

        let defaults = build(schedule: .init())
        XCTAssertNil(defaults.sleepWakeMinutes)
        XCTAssertNil(defaults.sleepBedtimeMinutes)

        let withoutThePage = build(schedule: nil)
        XCTAssertNil(withoutThePage.sleepWakeMinutes)
        XCTAssertNil(withoutThePage.sleepBedtimeMinutes)
    }

    /// The end of the onboarding: a profile with no record. Home's card is the
    /// empty one and already names the base plan's next slot for the schedule.
    func testTheNewParentsHomeCardShowsTheBasePlansNextSlot() throws {
        let now = try XCTUnwrap(AppClock.parse("2026-11-30T08:00:00"))
        let birth = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: -6, to: now))
        let baby = build(schedule: .init(wakeMinutes: 420, bedtimeMinutes: nil, napCount: nil), birthDate: birth)
        let context = container.mainContext
        context.insert(baby)
        try context.save()

        let settings = SleepPlanDeviceSettings(defaults: suite)
        settings.markScheduleCheckDone()
        let model = HomeSleepModel(settings: settings, context: { context }, storePutDown: { settings.setPutDown($0) })
        model.refresh(now: now)
        let card = try XCTUnwrap(model.reading).now.card
        XCTAssertEqual(card.state, .empty)

        let age = SleepUsualTable.correctedAgeMonths(birthDate: birth, gestationalWeeks: nil, now: now)
        XCTAssertEqual(age, 6)
        let base = SleepBasePlan.make(row: SleepUsualTable.row(month: age), schedule: baby.sleepSchedule(correctedAgeMonths: age))
        let minute = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        let nextNap = try XCTUnwrap(base.naps.first { $0.start > minute }, "a nap after 8:00 at six months")
        guard case .nap(let start, let overdue) = try XCTUnwrap(card.next) else {
            return XCTFail("the next slot is a nap: \(String(describing: card.next))")
        }
        XCTAssertEqual(start, nextNap.start)
        XCTAssertFalse(overdue)
    }

    // MARK: Facts

    /// The three facts whose second sentence speaks of the plan read their
    /// plan wording, and keep the number they are about.
    func testThePlanFactsKeepTheirNumbers() {
        LocalizationManager.shared.setLanguage(.en)
        let planFacts = OnboardingFacts.pool.filter { $0.key.hasPrefix("onboarding.plan.") }
        XCTAssertEqual(planFacts.count, 3)
        for fact in planFacts {
            XCTAssertNotEqual(fact.key.l, fact.key, "\(fact.key) has no text")
            XCTAssertTrue(fact.key.l.contains("\(fact.number)"), "\(fact.key) lost its number")
        }
    }

    /// A shown figure says what it counts; a figure that is one end of a range
    /// is not shown at all.
    func testEveryShownFigureHasItsCaptionAndRangeFactsShowNone() {
        let original = LocalizationManager.shared.language
        addTeardownBlock { LocalizationManager.shared.setLanguage(original) }
        let captioned = OnboardingFacts.pool.filter { $0.captionKey != nil }.map(\.key)
        XCTAssertEqual(captioned, ["onboarding.fact.newborn1", "onboarding.plan.fact_newborn2",
                                   "onboarding.fact.infant1", "onboarding.fact.older1", "onboarding.fact.older2"])
        for language in [SupportedLanguage.en, .ru] {
            LocalizationManager.shared.setLanguage(language)
            for fact in OnboardingFacts.pool {
                guard let key = fact.captionKey else { continue }
                XCTAssertNotEqual(key.l, key, "\(language) \(key) has no text")
            }
        }
    }
}
