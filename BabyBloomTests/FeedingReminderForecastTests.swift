import SwiftData
import UserNotifications
import XCTest
@testable import BabyBloom

/// The feeding reminder. With the day plan on it fires at the forecast Home's
/// next-feeding line shows, rebuilt on a save, a stop and a delete; off, at
/// 1.4.0's times. Both sides run through the store's own paths
/// (`TimerActions`), with the flag set through its seam, and the on side is
/// checked against the line Home itself reads.
@MainActor
final class FeedingReminderForecastTests: XCTestCase {

    private let center = FakeNotificationCenter()
    private let manager = NotificationManager.shared
    private let gap: TimeInterval = 150 * 60
    private var context: ModelContext!
    private var baby: Baby!
    private var suite: UserDefaults!
    private var suiteName = ""
    private var savedAfterChange: (@MainActor () -> Void)!
    private var savedDayPlanOn: (@MainActor () -> Bool)!
    private var savedRecord: (@MainActor (AnalyticsEvent.DayPlanUse) -> Void)!

    override func setUp() async throws {
        try await super.setUp()
        let manager = manager
        let previousCenter = manager.center
        savedAfterChange = TimerActions.afterChange
        savedDayPlanOn = TimerActions.dayPlanOn
        savedRecord = DayPlanUsage.record
        let defaults = UserDefaults.standard
        let keys = ["hasLoggedFirstFeeding", "bb.storedBabyName"]
        let saved = keys.map { defaults.object(forKey: $0) }
        addTeardownBlock { @MainActor in
            manager.center = previousCenter
            for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) }
        }
        manager.center = center
        TimerActions.afterChange = {}
        DayPlanUsage.record = { _ in }
        // Not the first feeding: its one-off requests stay out of the way.
        defaults.set(true, forKey: "hasLoggedFirstFeeding")
        suiteName = "FeedingReminderForecastTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        try newStore()
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
        TimerActions.dayPlanOn = savedDayPlanOn
        DayPlanUsage.record = savedRecord
        suite.removePersistentDomain(forName: suiteName)
        try await super.tearDown()
    }

    // MARK: Helpers

    /// An empty store with a baby of 4 months, and no pending request.
    private func newStore() throws {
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
        center.remove(Array(center.requests.keys))
    }

    private func flag(_ on: Bool) {
        TimerActions.dayPlanOn = { on }
    }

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
    @discardableResult
    private func feeds(_ count: Int, newest: Date) throws -> [FeedingEntry] {
        try (0..<count).map { try feed(at: newest.addingTimeInterval(-Double($0) * gap)) }
    }

    private var feedingsNow: [Date] { TimerActions.recentFeedingTimes(in: context) }

    /// The time Home's next-feeding line shows, read by Home's own model;
    /// nil once it shows the last feeding or nothing.
    private func lineTime() -> Date? {
        let context = context!
        let model = HomeSleepModel(settings: SleepPlanDeviceSettings(defaults: suite),
                                   context: { context }, storePutDown: { _ in })
        model.refresh(now: AppClock.now)
        guard case .next(let next) = model.reading?.feeding else { return nil }
        return next
    }

    /// Seconds from now to the pending feeding reminder; nil when none waits.
    private var reminderDelay: TimeInterval? {
        (center.requests["bb.feeding.reminder"]?.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval
    }

    private var longFeedAlert: UNNotificationRequest? { center.requests["bb.feeding.active.bf"] }

    private func delay(to date: Date?) throws -> TimeInterval {
        try XCTUnwrap(date).timeIntervalSince(AppClock.now)
    }

    // MARK: Stop

    /// A breastfeed 14:00 to 14:30 among feedings 150 min apart: on, the push
    /// comes at 16:40, the line's time; off, the age's interval after the stop.
    func testAStoppedBreastfeedPushesAtTheLinesTime() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            let start = AppClock.now.addingTimeInterval(-30 * 60)
            try feeds(6, newest: start.addingTimeInterval(-gap))
            let running = try feed(at: start, running: true)
            let due = start.addingTimeInterval(gap + 10 * 60)
            XCTAssertEqual(lineTime(), due)

            XCTAssertTrue(TimerActions.stop(entryID: running.id, kind: .feeding, in: context))
            XCTAssertNil(longFeedAlert)
            if on {
                XCTAssertEqual(lineTime(), due, "a stop leaves the line where it was")
                XCTAssertEqual(try XCTUnwrap(reminderDelay), try delay(to: due), accuracy: 2)
            } else {
                let table = try XCTUnwrap(FeedingRhythm.interval(ageMonths: 4))
                XCTAssertEqual(try XCTUnwrap(reminderDelay), table, accuracy: 2, "off: 1.4.0, from the stop")
                XCTAssertNotEqual(table, try delay(to: due), accuracy: 60, "the case the change is for")
            }
        }
    }

    // MARK: Save

    /// On, the forecast over the feedings with the new one; off, the interval
    /// learned from the feedings before it, from now. The long-feed alert
    /// stays as it was either way.
    func testASaveFollowsTheForecast() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            try feeds(6, newest: AppClock.now.addingTimeInterval(-100 * 60))
            let before = feedingsNow
            TimerActions.startBreastfeed(in: context)
            XCTAssertNotNil(longFeedAlert, "the long-feed alert as before")
            let learned = try XCTUnwrap(FeedingRhythm.interval(ageMonths: 4, recentFeedings: before))
            if on {
                let line = try delay(to: lineTime())
                XCTAssertEqual(try XCTUnwrap(reminderDelay), line, accuracy: 2)
                XCTAssertNotEqual(learned, line, accuracy: 60, "the 100-minute gap counts once it is logged")
            } else {
                XCTAssertEqual(try XCTUnwrap(reminderDelay), learned, accuracy: 2, "off: 1.4.0")
            }
        }
    }

    // MARK: Delete

    /// On, the forecast of the feedings left; off, 1.4.0's re-anchoring on
    /// the newest of them.
    func testADeleteRebuildsOnTheFeedingsLeft() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            try feeds(4, newest: AppClock.now.addingTimeInterval(-40 * 60))
            let mistake = try feed(at: AppClock.now.addingTimeInterval(-5 * 60))
            TimerActions.delete(feedings: [mistake], in: context)
            let left = feedingsNow
            if on {
                XCTAssertEqual(try XCTUnwrap(reminderDelay), try delay(to: lineTime()), accuracy: 2)
            } else {
                let reanchored = try XCTUnwrap(manager.reanchoredDelay(
                    interval: FeedingRhythm.interval(ageMonths: 4, recentFeedings: left), anchor: left.first))
                XCTAssertEqual(try XCTUnwrap(reminderDelay), reanchored, accuracy: 2, "off: 1.4.0")
            }
        }
    }

    /// On, an older feeding deleted while a breastfeed runs: the push counts
    /// from the running feed's start, at the line's time, and the long-feed
    /// alert stays.
    func testADeleteWhileAFeedRunsKeepsItsAlertAndAnchorsOnIt() throws {
        flag(true)
        let older = try feeds(6, newest: AppClock.now.addingTimeInterval(-gap))
        TimerActions.startBreastfeed(in: context)
        XCTAssertNotNil(longFeedAlert)
        TimerActions.delete(feedings: [older[1]], in: context)
        let line = try XCTUnwrap(lineTime())
        XCTAssertEqual(try delay(to: feedingsNow.first), 0, accuracy: 2, "the running feed is the anchor")
        XCTAssertEqual(try XCTUnwrap(reminderDelay), try delay(to: line), accuracy: 2)
        XCTAssertNotNil(longFeedAlert, "a feed still runs")
    }

    // MARK: No push

    /// On, a forecast already past posts nothing and takes the old request
    /// away, as a delete does in 1.4.0; so does an age with no forecast and a
    /// delete of the only feeding.
    func testATimeAlreadyPastOrNoForecastPostsNothing() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            let start = AppClock.now.addingTimeInterval(-3 * 3600)
            try feeds(6, newest: start.addingTimeInterval(-gap))
            let running = try feed(at: start, running: true)
            manager.onFeedingSaved(ageMonths: 4, babyName: baby.name, runningBreastfeedStart: start,
                                   feedingsNow: [start], dayPlanOn: false)
            XCTAssertNotNil(reminderDelay, "a request from before to take away")
            XCTAssertTrue(TimerActions.stop(entryID: running.id, kind: .feeding, in: context))
            XCTAssertNil(lineTime(), "the line shows the last feeding")
            if on {
                XCTAssertNil(reminderDelay, "a time already past: no push, the old one gone")
            } else {
                XCTAssertNotNil(reminderDelay, "off: the age's interval from the stop")
            }
        }

        flag(true)
        try newStore()
        let only = TimerActions.startBreastfeed(in: context)
        XCTAssertNotNil(reminderDelay)
        TimerActions.delete(feedings: [only], in: context)
        XCTAssertNil(reminderDelay, "nothing left, no forecast")
        XCTAssertNil(longFeedAlert, "no feed runs")

        manager.onFeedingSaved(ageMonths: 12, babyName: baby.name, runningBreastfeedStart: nil,
                               feedingsNow: [AppClock.now], dayPlanOn: true)
        XCTAssertNil(reminderDelay, "no forecast from 12 months")
    }

    // MARK: Long-feed alert

    /// When the long-feed alert fires, counted as the reminder's delay is;
    /// nil when none waits.
    private var longFeedFireDate: Date? {
        (longFeedAlert?.trigger as? UNTimeIntervalNotificationTrigger).map {
            AppClock.now.addingTimeInterval($0.timeInterval)
        }
    }

    /// A breastfeed started 10 minutes ago, its alert posted as its start
    /// posted it: 40 minutes after that start.
    @discardableResult
    private func breastfeedRunningForTenMinutes() throws -> FeedingEntry {
        let running = try feed(at: AppClock.now.addingTimeInterval(-10 * 60), running: true)
        manager.onFeedingSaved(ageMonths: 4, babyName: baby.name,
                               runningBreastfeedStart: TimerActions.runningBreastfeedStart(in: context),
                               feedingsNow: feedingsNow, dayPlanOn: TimerActions.dayPlanOn())
        XCTAssertEqual(try XCTUnwrap(longFeedFireDate).timeIntervalSince(running.startTime), 40 * 60, accuracy: 2)
        return running
    }

    /// The add sheet's save of a bottle, as `AddFeedingSheet.save` makes it.
    @discardableResult
    private func saveBottleFromTheSheet() throws -> FeedingEntry {
        let entry = FeedingEntry(startTime: AppClock.now, type: .formula, volumeML: 120)
        entry.endTime = entry.startTime
        entry.baby = baby
        context.insert(entry)
        try context.save()
        manager.onFeedingSaved(ageMonths: 4, babyName: baby.name,
                               runningBreastfeedStart: TimerActions.runningBreastfeedStart(in: context),
                               feedingsNow: feedingsNow, dayPlanOn: TimerActions.dayPlanOn())
        return entry
    }

    /// A bottle saved while a breastfeed runs leaves that feed's alert
    /// pending at the same moment, with the day plan on and off.
    func testABottleSavedWhileABreastfeedRunsKeepsTheLongFeedAlert() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            try breastfeedRunningForTenMinutes()
            let fireDate = try XCTUnwrap(longFeedFireDate)
            try saveBottleFromTheSheet()
            XCTAssertEqual(try XCTUnwrap(longFeedFireDate).timeIntervalSince(fireDate), 0, accuracy: 2,
                           "on: \(on)")
            XCTAssertEqual(longFeedAlert?.content.interruptionLevel, .timeSensitive)
        }
    }

    /// That bottle deleted again: the alert still waits, at the same moment.
    func testDeletingTheBottleKeepsTheLongFeedAlert() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            try breastfeedRunningForTenMinutes()
            let fireDate = try XCTUnwrap(longFeedFireDate)
            let bottle = try saveBottleFromTheSheet()
            TimerActions.delete(feedings: [bottle], in: context)
            XCTAssertEqual(try XCTUnwrap(longFeedFireDate).timeIntervalSince(fireDate), 0, accuracy: 2,
                           "on: \(on)")
        }
    }

    /// The breastfeed stopped after the bottle: no alert is left.
    func testStoppingTheBreastfeedCancelsTheLongFeedAlert() throws {
        for on in [false, true] {
            try newStore()
            flag(on)
            let running = try breastfeedRunningForTenMinutes()
            try saveBottleFromTheSheet()
            XCTAssertTrue(TimerActions.stop(entryID: running.id, kind: .feeding, in: context))
            XCTAssertNil(longFeedAlert, "on: \(on)")
        }
    }

    /// Two breastfeeds running: the alert counts from the newest; stopped or
    /// deleted, it moves to the other; the last one stopped, none is left.
    func testWithTwoRunningBreastfeedsTheAlertFollowsTheNewest() throws {
        for removeByDelete in [false, true] {
            try newStore()
            flag(true)
            let older = try breastfeedRunningForTenMinutes()
            let newer = TimerActions.startBreastfeed(in: context)
            XCTAssertEqual(try XCTUnwrap(longFeedFireDate).timeIntervalSince(newer.startTime), 40 * 60,
                           accuracy: 2, "the newest start counts")

            if removeByDelete {
                TimerActions.delete(feedings: [newer], in: context)
            } else {
                XCTAssertTrue(TimerActions.stop(entryID: newer.id, kind: .feeding, in: context))
            }
            XCTAssertEqual(try XCTUnwrap(longFeedFireDate).timeIntervalSince(older.startTime), 40 * 60,
                           accuracy: 2, "back to the one still running")

            XCTAssertTrue(TimerActions.stop(entryID: older.id, kind: .feeding, in: context))
            XCTAssertNil(longFeedAlert, "none runs")
        }
    }

    /// The moment counts from the start, not from the call; once it has
    /// gone by, or with no breastfeed running, there is nothing to post.
    func testLongFeedDelayCountsFromTheStart() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(try XCTUnwrap(manager.longFeedDelay(runningBreastfeedStart: now.addingTimeInterval(-10 * 60),
                                                           now: now)), 30 * 60, accuracy: 0.001)
        XCTAssertNil(manager.longFeedDelay(runningBreastfeedStart: now.addingTimeInterval(-40 * 60), now: now))
        XCTAssertNil(manager.longFeedDelay(runningBreastfeedStart: nil, now: now))
    }
}
