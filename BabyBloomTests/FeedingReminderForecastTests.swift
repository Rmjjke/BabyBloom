import SwiftData
import UserNotifications
import XCTest
@testable import BabyBloom

/// The feeding reminder. With the day plan on it fires at the forecast Home's
/// next-feeding line shows, rebuilt on a save, a stop and a delete; off, at
/// 1.4.0's times. The test host runs with the flag off, so the store's own
/// paths (`TimerActions`) show the off side and the on side passes the flag.
@MainActor
final class FeedingReminderForecastTests: XCTestCase {

    private let center = FakeNotificationCenter()
    private let manager = NotificationManager.shared
    private let gap: TimeInterval = 150 * 60
    private var context: ModelContext!
    private var baby: Baby!
    private var savedAfterChange: (@MainActor () -> Void)!

    override func setUp() async throws {
        try await super.setUp()
        let manager = manager
        let previousCenter = manager.center
        savedAfterChange = TimerActions.afterChange
        let defaults = UserDefaults.standard
        let keys = ["hasLoggedFirstFeeding", "bb.storedBabyName"]
        let saved = keys.map { defaults.object(forKey: $0) }
        addTeardownBlock { @MainActor in
            manager.center = previousCenter
            for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) }
        }
        manager.center = center
        TimerActions.afterChange = {}
        // Not the first feeding: its one-off requests stay out of the way.
        defaults.set(true, forKey: "hasLoggedFirstFeeding")

        let schema = AppSchema.schema
        let container = try ModelContainer(for: schema, configurations: [
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none),
        ])
        context = ModelContext(container)
        let birth = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -130, to: AppClock.now))
        baby = Baby(name: "Mia", birthDate: birth, gender: .female, feedingType: .breast)
        context.insert(baby)
        try context.save()
        XCTAssertEqual(baby.ageInMonths, 4)
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
        try await super.tearDown()
    }

    // MARK: Helpers

    /// A breastfeed when `running`, else a 20-minute bottle.
    @discardableResult
    private func feed(at start: Date, running: Bool = false) throws -> FeedingEntry {
        let entry = running
            ? FeedingEntry(startTime: start, type: .breast, side: .left, volumeML: nil)
            : FeedingEntry(startTime: start, type: .formula, volumeML: 120)
        if !running { entry.endTime = start.addingTimeInterval(20 * 60) }
        entry.baby = baby
        context.insert(entry)
        try context.save()
        return entry
    }

    /// `count` finished feedings `gap` apart, the newest at `newest`.
    private func feeds(_ count: Int, newest: Date) throws {
        for step in 0..<count { try feed(at: newest.addingTimeInterval(-Double(step) * gap)) }
    }

    private var feedingsNow: [Date] { TimerActions.recentFeedingTimes(in: context) }

    /// The time Home's line shows: its forecast over the same store, while ahead.
    private func lineTime() -> Date? {
        let forecast = FeedingRhythm.forecast(newestFirst: feedingsNow, ageMonths: baby.ageInMonths)
        guard case .next(let next) = FeedingLine.read(forecast, now: AppClock.now) else { return nil }
        return next
    }

    /// Seconds from now to the pending feeding reminder; nil when none waits.
    private var reminderDelay: TimeInterval? {
        (center.requests["bb.feeding.reminder"]?.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval
    }

    private func delay(to date: Date?) throws -> TimeInterval {
        try XCTUnwrap(date).timeIntervalSince(AppClock.now)
    }

    // MARK: Stop

    /// A breastfeed 14:00 to 14:30 among feedings 150 min apart: on, the push
    /// comes at 16:40, the line's time; off, the age's interval after the stop.
    func testAStoppedBreastfeedPushesAtTheLinesTime() throws {
        let start = AppClock.now.addingTimeInterval(-30 * 60)
        try feeds(6, newest: start.addingTimeInterval(-gap))
        let running = try feed(at: start, running: true)
        let due = start.addingTimeInterval(gap + 10 * 60)
        XCTAssertEqual(lineTime(), due)

        XCTAssertTrue(TimerActions.stop(entryID: running.id, kind: .feeding, in: context))
        let table = try XCTUnwrap(FeedingRhythm.interval(ageMonths: 4))
        XCTAssertEqual(try XCTUnwrap(reminderDelay), table, accuracy: 2, "off: 1.4.0, from the stop")
        XCTAssertNotEqual(table, try delay(to: due), accuracy: 60, "the case the change is for")

        manager.onFeedingTimerStopped(ageMonths: baby.ageInMonths, feedingsNow: feedingsNow, dayPlanOn: true)
        XCTAssertEqual(lineTime(), due, "a stop leaves the line where it was")
        XCTAssertEqual(try XCTUnwrap(reminderDelay), try delay(to: due), accuracy: 2)
        XCTAssertNil(center.requests["bb.feeding.active.bf"])
    }

    // MARK: Save

    /// On, the forecast over the feedings with the new one; off, the interval
    /// learned from the feedings before it, from now. The long-feed alert
    /// stays as it was either way.
    func testASaveFollowsTheForecast() throws {
        try feeds(6, newest: AppClock.now.addingTimeInterval(-100 * 60))
        let before = feedingsNow
        TimerActions.startBreastfeed(in: context)
        let learned = try XCTUnwrap(FeedingRhythm.interval(ageMonths: 4, recentFeedings: before))
        XCTAssertEqual(try XCTUnwrap(reminderDelay), learned, accuracy: 2, "off: 1.4.0")
        XCTAssertNotNil(center.requests["bb.feeding.active.bf"])

        manager.onFeedingSaved(ageMonths: baby.ageInMonths, babyName: baby.name, isActiveBF: true,
                               recentFeedingTimes: before, feedingsNow: feedingsNow, dayPlanOn: true)
        let line = try delay(to: lineTime())
        XCTAssertEqual(try XCTUnwrap(reminderDelay), line, accuracy: 2)
        XCTAssertNotEqual(learned, line, accuracy: 60, "the 100-minute gap counts once it is logged")
        XCTAssertNotNil(center.requests["bb.feeding.active.bf"], "the long-feed alert as before")
    }

    // MARK: Delete

    /// On, the forecast of the feedings left; off, 1.4.0's re-anchoring on
    /// the newest of them.
    func testADeleteRebuildsOnTheFeedingsLeft() throws {
        try feeds(4, newest: AppClock.now.addingTimeInterval(-40 * 60))
        let mistake = try feed(at: AppClock.now.addingTimeInterval(-5 * 60))
        TimerActions.delete(feedings: [mistake], in: context)
        let left = feedingsNow
        let reanchored = try XCTUnwrap(manager.reanchoredDelay(
            interval: FeedingRhythm.interval(ageMonths: 4, recentFeedings: left), anchor: left.first))
        XCTAssertEqual(try XCTUnwrap(reminderDelay), reanchored, accuracy: 2, "off: 1.4.0")

        manager.onFeedingDeleted(ageMonths: baby.ageInMonths, remainingActive: false,
                                 remainingFeedingTimes: left, dayPlanOn: true)
        XCTAssertEqual(try XCTUnwrap(reminderDelay), try delay(to: lineTime()), accuracy: 2)
    }

    // MARK: No push

    /// On, a forecast already past posts nothing and takes the old request
    /// away, as a delete does in 1.4.0; so does an age with no forecast.
    func testATimeAlreadyPastOrNoForecastPostsNothing() throws {
        let start = AppClock.now.addingTimeInterval(-3 * 3600)
        try feeds(6, newest: start.addingTimeInterval(-gap))
        let running = try feed(at: start, running: true)
        XCTAssertTrue(TimerActions.stop(entryID: running.id, kind: .feeding, in: context))
        XCTAssertNotNil(reminderDelay, "off: the age's interval from the stop")
        XCTAssertNil(lineTime(), "the line shows the last feeding")

        manager.onFeedingTimerStopped(ageMonths: baby.ageInMonths, feedingsNow: feedingsNow, dayPlanOn: true)
        XCTAssertNil(reminderDelay)

        manager.onFeedingSaved(ageMonths: 12, babyName: baby.name, isActiveBF: false,
                               feedingsNow: [AppClock.now], dayPlanOn: true)
        XCTAssertNil(reminderDelay, "no forecast from 12 months")
    }
}
