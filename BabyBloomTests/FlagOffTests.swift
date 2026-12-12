import SwiftData
import XCTest
@testable import BabyBloom

/// With the 1.6 flag off the app is 1.5.0's. Each gate of a 1.6 surface that
/// sits outside the engine is pinned here from both sides: off, absent or
/// inert; on, present.
final class FlagOffTests: XCTestCase {

    // MARK: Age Format

    func testAgeFormatIsOfferedOnlyWithTheFlag() {
        forceRhythm(false)
        XCTAssertFalse(AgeFormat.isOffered)
        forceRhythm(true)
        XCTAssertTrue(AgeFormat.isOffered)
    }

    func testAStoredAgeFormatReadsAsAutomaticWithTheFlagOff() {
        let stored = UserDefaults.standard.string(forKey: AgeFormat.key)
        addTeardownBlock { UserDefaults.standard.set(stored, forKey: AgeFormat.key) }
        UserDefaults.standard.set(AgeFormat.monthsDays.rawValue, forKey: AgeFormat.key)

        forceRhythm(false)
        XCTAssertEqual(AgeFormat.current, .automatic)
        for format in AgeFormat.allCases {
            XCTAssertEqual(format.inForce, .automatic, format.rawValue)
        }
        // Kept: the choice is back once the flag is on.
        XCTAssertEqual(UserDefaults.standard.string(forKey: AgeFormat.key), AgeFormat.monthsDays.rawValue)

        forceRhythm(true)
        XCTAssertEqual(AgeFormat.current, .monthsDays)
        for format in AgeFormat.allCases {
            XCTAssertEqual(format.inForce, format, format.rawValue)
        }
    }

    // MARK: Time Entry

    func testTimeEntryIsOfferedOnlyWithTheFlag() {
        forceRhythm(false)
        XCTAssertFalse(TimeEntry.isOffered)
        forceRhythm(true)
        XCTAssertTrue(TimeEntry.isOffered)
    }

    /// Off, every field is the wheels even with Keypad stored (or set by the
    /// launch argument, which lands in the same defaults).
    func testAStoredKeypadReadsAsWheelsWithTheFlagOff() {
        let stored = UserDefaults.standard.string(forKey: TimeEntry.key)
        addTeardownBlock { UserDefaults.standard.set(stored, forKey: TimeEntry.key) }
        UserDefaults.standard.set(TimeEntry.keypad.rawValue, forKey: TimeEntry.key)

        forceRhythm(false)
        XCTAssertEqual(TimeEntry.current, .wheels)
        XCTAssertEqual(TimeEntry.keypad.inForce, .wheels)
        XCTAssertEqual(UserDefaults.standard.string(forKey: TimeEntry.key), TimeEntry.keypad.rawValue)

        forceRhythm(true)
        XCTAssertEqual(TimeEntry.current, .keypad)
        XCTAssertEqual(TimeEntry.keypad.inForce, .keypad)
    }

    // MARK: The paywall list

    func testThePaywallSellsTheFittedPlanOnlyWithTheFlag() {
        forceRhythm(false)
        XCTAssertEqual(PremiumFeatureList.features.map(\.key),
                       ["onboarding.premium.f1", "onboarding.premium.f5_released", "onboarding.premium.f6", "onboarding.premium.f3"])
        XCTAssertEqual(PremiumFeatureList.features.first?.icon, "infinity")

        forceRhythm(true)
        XCTAssertEqual(PremiumFeatureList.features.map(\.key),
                       ["onboarding.premium.f7", "onboarding.premium.f5", "onboarding.premium.f6", "onboarding.premium.f3"])
        XCTAssertEqual(PremiumFeatureList.features.first?.icon, "sparkles")
    }

    /// Row 2 sells what the build has: 1.5.0's charts of feeds, sleep and
    /// diapers with the flag off, the trends and Day Rhythm with it on.
    func testThePaywallListReadsEachBuildsOwnTextInEnglish() {
        let original = LocalizationManager.shared.language
        addTeardownBlock { LocalizationManager.shared.setLanguage(original) }
        LocalizationManager.shared.setLanguage(.en)

        // The report row keeps its dash off the line's start with a no-break space.
        let report = "Pediatrician report and data export\u{00A0}— PDF, CSV"
        forceRhythm(false)
        XCTAssertEqual(PremiumFeatureList.features.map { $0.key.l }, [
            "Unlimited tracking history",
            "Weekly charts of feeds, sleep and diapers",
            "Weekly gain in grams and centile trend",
            report,
        ])

        forceRhythm(true)
        XCTAssertEqual(PremiumFeatureList.features.map { $0.key.l }, [
            "A day plan fitted to your baby's logged days, and tomorrow's plan",
            "Weekly charts, sleep trends and Day Rhythm",
            "Weekly gain in grams and centile trend",
            report,
        ])
    }
}

#if targetEnvironment(simulator)
/// Fixed nap times: the seed fixes the first nap's start at 09:30, where the
/// table's is 09:00.
@MainActor
final class FlagOffNapTimesTests: XCTestCase {

    private var stores: [SeededStore] = []
    private var suiteName = ""
    private var suite: UserDefaults!
    private var settings: SleepPlanDeviceSettings!

    override func setUp() {
        super.setUp()
        SleepFitCache.shared.reset()
        SleepWeekCache.shared.reset()
        suiteName = "FlagOffNapTimesTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        settings.markScheduleCheckDone()
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        stores.removeAll()
        SleepFitCache.shared.reset()
        super.tearDown()
    }

    private func seeded() throws -> SeededStore {
        let store = try SeededStore(.myScheduleFixed, at: "2026-11-30T08:00:00")
        stores.append(store)
        return store
    }

    private func reading(_ store: SeededStore) throws -> SleepPlanReading {
        try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: .table, now: store.now))
    }

    func testFixedTimesMoveNoPlanTimeWithTheFlagOff() throws {
        let store = try seeded()
        forceRhythm(false)
        let off = try reading(store)
        XCTAssertFalse(off.schedule.hasFixedTimes)
        // The plan, the reminder chain and the widget all read this schedule.
        XCTAssertFalse(store.baby.sleepSchedule.hasFixedTimes)

        forceRhythm(true)
        let on = try reading(store)
        XCTAssertTrue(on.schedule.hasFixedTimes)
        XCTAssertEqual(on.plan.naps.first?.start, 570)

        // Off reads exactly as the same store with no time fixed.
        let stored = store.baby.sleepFixedNapTimes
        store.baby.sleepFixedNapTimes = nil
        let unfixed = try reading(store)
        store.baby.sleepFixedNapTimes = stored
        XCTAssertEqual(off.plan.naps.map(\.start), unfixed.plan.naps.map(\.start))
        XCTAssertEqual(off.plan.naps.map(\.end), unfixed.plan.naps.map(\.end))
        XCTAssertEqual(off.plan.bedtimeMinutes, unfixed.plan.bedtimeMinutes)
        XCTAssertNotEqual(off.plan.naps.first?.start, 570)
    }

    func testTheScheduleScreenHasNoNapTimesSectionWithTheFlagOff() throws {
        let store = try seeded()
        forceRhythm(false)
        let off = SleepScheduleEdit(saved: .init(store.baby), ageMonths: 6)
        XCTAssertNil(off.saved.fixedNapTimes)
        XCTAssertNil(SleepNapTimesContent(off))

        forceRhythm(true)
        let on = SleepScheduleEdit(saved: .init(store.baby), ageMonths: 6)
        XCTAssertNotNil(on.saved.fixedNapTimes)
        XCTAssertNotNil(SleepNapTimesContent(on))
    }

    func testASaveWithTheFlagOffKeepsTheStoredTimes() throws {
        let store = try seeded()
        let stored = store.baby.sleepFixedNapTimes
        XCTAssertNotNil(stored)
        forceRhythm(false)
        var saved = SleepScheduleEdit.Saved(store.baby)
        saved.wakeMinutes = 435
        SleepScheduleStore.save(saved, to: store.baby, from: .schedule, in: store.context)
        XCTAssertEqual(store.baby.sleepWakeMinutes, 435)
        XCTAssertEqual(store.baby.sleepFixedNapTimes, stored)
    }
}
#endif
