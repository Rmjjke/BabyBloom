import SwiftData
import XCTest
@testable import BabyBloom

/// What Home reads for its card and notice, and what their buttons store. The
/// days are the launch seeds, in the device's time zone as the app reads them.
@MainActor
final class HomeSleepModelTests: XCTestCase {

    private var suite: UserDefaults!
    private var suiteName = ""
    private var settings: SleepPlanDeviceSettings!
    private var container: ModelContainer!
    private var savedAfterChange: (@MainActor () -> Void)!
    private var savedRecord: (@MainActor (AnalyticsEvent.DayPlanUse) -> Void)!
    private var uses: [AnalyticsEvent.DayPlanUse] = []

    override func setUp() async throws {
        savedRecord = DayPlanUsage.record
        uses = []
        DayPlanUsage.record = { [unowned self] in self.uses.append($0) }
        suiteName = "HomeSleepModelTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = {}
        container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
    }

    override func tearDown() async throws {
        DayPlanUsage.record = savedRecord
        TimerActions.afterChange = savedAfterChange
        suite.removePersistentDomain(forName: suiteName)
        container = nil
    }

    // MARK: Helpers

    private var context: ModelContext { container.mainContext }

    /// A new one reads as a new launch does: the settings stay, what it kept
    /// does not.
    private func launch() -> HomeSleepModel {
        let (context, settings) = (self.context, self.settings!)
        return HomeSleepModel(settings: settings, context: { context }, storePutDown: { settings.setPutDown($0) })
    }

    private func at(_ time: String) throws -> Date {
        try XCTUnwrap(AppClock.parse("2026-11-30T\(time):00"))
    }

    private func nextDay(_ date: Date) throws -> Date {
        try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: date))
    }

    @discardableResult
    private func seed(_ scenario: SeedScenario, at time: String) throws -> (baby: Baby, now: Date) {
        let now = try at(time)
        scenario.seedDayPlan(into: context, now: now)
        return (try XCTUnwrap(context.fetch(FetchDescriptor<Baby>()).first), now)
    }

    private func read(_ model: HomeSleepModel, at now: Date) throws -> HomeSleepModel.Reading {
        model.refresh(now: now)
        return try XCTUnwrap(model.reading)
    }

    // MARK: The reading

    func testWithNoBabyThereIsNothingToShow() throws {
        let model = launch()
        model.refresh(now: try at("11:00"))
        XCTAssertNil(model.reading)
    }

    func testTheSeededDaysReadTheirStates() throws {
        let days: [(SeedScenario, String, SleepCard.State)] = [
            (.nightBroken3TopUp0700, "06:30", .toppingUp), (.dayOnPlan, "10:00", .sleepRunning),
            (.sleepRunning0300, "03:00", .sleepRunning), (.firstDay, "11:00", .empty),
            (.nightWaking0300, "03:00", .nightWaking), (.morningEarly0530, "06:30", .earlyMorning),
            (.nightNotLogged, "09:00", .nightNotLogged), (.dayNotStarted, "09:00", .dayNotStarted),
            (.age37m, "11:00", .nightOnly), (.dayAbandoned, "19:30", .seemsNotLogged),
            (.napMissed, "11:00", .timeToSleep), (.dayOnPlan, "07:02", .justWoke),
            (.dayOnPlan, "12:50", .soon), (.dayOnPlan, "08:00", .nextSleep),
        ]
        for (scenario, time, state) in days {
            let (_, now) = try seed(scenario, at: time)
            XCTAssertEqual(try read(launch(), at: now).now.card.state, state, "\(scenario) at \(time)")
            try empty()
        }
        XCTAssertEqual(Set(days.map(\.2)), Set(SleepCard.State.allCases).subtracting([.gettingAcquainted]))
    }

    private func empty() throws {
        for baby in try context.fetch(FetchDescriptor<Baby>()) { context.delete(baby) }
        for entry in try context.fetch(FetchDescriptor<SleepEntry>()) { context.delete(entry) }
        try context.save()
    }

    /// A record whose end is ahead of the clock reads as asleep, and has no
    /// timer to stop.
    func testOnlyASleepWithNoEndIsTheRunningOne() throws {
        let (_, now) = try seed(.dayOnPlan, at: "10:00")
        let open = try XCTUnwrap(context.fetch(FetchDescriptor<SleepEntry>()).first(where: \.isActive))
        let running = try read(launch(), at: now)
        XCTAssertEqual(running.running?.id, open.id)

        open.endTime = now.addingTimeInterval(1800)
        try context.save()
        let ahead = try read(launch(), at: now)
        XCTAssertEqual(ahead.now.card.state, .sleepRunning)
        XCTAssertNil(ahead.running)
    }

    /// The card's words agree with the baby: the reading carries the sex the
    /// profile holds now, an edit included.
    func testTheReadingCarriesTheBabysSex() throws {
        let (baby, now) = try seed(.dayOnPlan, at: "10:47")
        XCTAssertEqual(try read(launch(), at: now).girl, true)

        baby.gender = .male
        try context.save()
        XCTAssertEqual(try read(launch(), at: now).girl, false)
    }

    /// The correction stops at two years, so the age line stops naming it.
    func testTheAgeIsCorrectedOnlyWhereTheDateIs() throws {
        let (baby, now) = try seed(.dayOnPlan, at: "11:00")
        XCTAssertEqual(try read(launch(), at: now).age, .init(month: 6, isCorrected: false))
        baby.gestationalWeeks = 30
        XCTAssertEqual(try read(launch(), at: now).age, .init(month: 4, isCorrected: true))
        baby.birthDate = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: -30, to: now))
        XCTAssertEqual(try read(launch(), at: now).age, .init(month: 30, isCorrected: false))
    }

    // MARK: The next feeding

    @discardableResult
    private func feed(_ baby: Baby, at time: String, running: Bool = false) throws -> FeedingEntry {
        let start = try at(time)
        let entry = FeedingEntry(startTime: start, type: .formula, volumeML: 120)
        entry.endTime = running ? nil : start.addingTimeInterval(900)
        entry.baby = baby
        context.insert(entry)
        try context.save()
        return entry
    }

    /// The widget's read of the store, copied: its timeline needs the App
    /// Group, so this checks the inputs and the function, not its code.
    private func widgetForecast(_ baby: Baby, at now: Date) throws -> FeedingRhythm.Forecast? {
        var newest = FetchDescriptor<FeedingEntry>(sortBy: [SortDescriptor(\.startTime, order: .reverse)])
        newest.fetchLimit = 50
        return FeedingRhythm.forecast(newestFirst: try context.fetch(newest).map(\.startTime),
                                      ageMonths: Baby.months(from: baby.birthDate, to: now))
    }

    func testTheFeedingLineIsTheWidgetsForecastThenTheLastFeeding() throws {
        let (baby, now) = try seed(.dayOnPlan, at: "13:00")
        XCTAssertNil(try read(launch(), at: now).feeding, "nothing logged, no forecast")
        for time in ["06:40", "09:50", "12:30"] { try feed(baby, at: time) }
        let forecast = try XCTUnwrap(widgetForecast(baby, at: now))
        XCTAssertEqual(forecast.last, try at("12:30"))
        XCTAssertEqual(try read(launch(), at: now).feeding, .next(forecast.next))
        XCTAssertEqual(try read(launch(), at: forecast.next.addingTimeInterval(-1)).feeding, .next(forecast.next))
        XCTAssertEqual(try read(launch(), at: forecast.next).feeding, .last(forecast.last), "a fact once due")
        let late = forecast.last.addingTimeInterval(FeedingLine.shownFor)
        XCTAssertEqual(try read(launch(), at: late).feeding, .last(forecast.last))
        XCTAssertNil(try read(launch(), at: late.addingTimeInterval(1)).feeding, "12 hours on, nothing")
    }

    /// The forecast counts from the newest start, a running feed's too.
    func testARunningFeedIsTheNewestFeeding() throws {
        let (baby, now) = try seed(.dayOnPlan, at: "13:00")
        for time in ["06:40", "09:50"] { try feed(baby, at: time) }
        try feed(baby, at: "12:50", running: true)
        let forecast = try XCTUnwrap(widgetForecast(baby, at: now))
        XCTAssertEqual(forecast.last, try at("12:50"))
        XCTAssertEqual(try read(launch(), at: now).feeding, .next(forecast.next))
    }

    /// From 12 months by the birth date, not the corrected age.
    func testTheLineEndsAtTwelveMonths() throws {
        let (baby, now) = try seed(.dayOnPlan, at: "13:00")
        try feed(baby, at: "12:30")
        let calendar = Calendar.current
        baby.birthDate = try XCTUnwrap(calendar.date(byAdding: .month, value: -12, to: now))
        baby.gestationalWeeks = 30
        XCTAssertNil(try read(launch(), at: now).feeding)
        XCTAssertNil(try widgetForecast(baby, at: now), "the widget's forecast ends there too")
        baby.birthDate = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: baby.birthDate))
        XCTAssertNotNil(try read(launch(), at: now).feeding, "a day short of 12 months")
    }

    // MARK: "Check your schedule"

    func testAnUpdatedParentSeesCheckYourScheduleOnce() throws {
        let (_, now) = try seed(.updatedFromPrevious, at: "11:00")
        let first = launch()
        let reading = try read(first, at: now)
        XCTAssertEqual(reading.now.notice, .checkSchedule)
        let row = try XCTUnwrap(SleepUsualTable.row(month: 6))
        XCTAssertEqual([reading.schedule.wakeMinutes, reading.schedule.bedtimeMinutes],
                       [row.defaultWake, row.defaultBedtime])
        XCTAssertEqual(try read(launch(), at: now).now.notice, .checkSchedule, "read, but never on screen")

        first.wasOnScreen(.checkSchedule)
        XCTAssertEqual(try read(first, at: now).now.notice, .checkSchedule, "it stays until it is closed")
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .checkSchedule, "the second launch")

        first.close(.checkSchedule, now: now)
        XCTAssertNotEqual(first.reading?.now.notice, .checkSchedule)
        // It can report itself once more while it leaves the screen.
        first.wasOnScreen(.checkSchedule)
        XCTAssertNotEqual(try read(first, at: now).now.notice, .checkSchedule)
    }

    /// Closed before its place on the screen was reported.
    func testACloseAloneIsEnoughForTheNextLaunch() throws {
        let (_, now) = try seed(.updatedFromPrevious, at: "11:00")
        let first = launch()
        _ = try read(first, at: now)
        first.close(.checkSchedule, now: now)
        XCTAssertNotEqual(first.reading?.now.notice, .checkSchedule)
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .checkSchedule)
    }

    func testAParentWhoSetATimeIsNotAsked() throws {
        let (baby, now) = try seed(.updatedFromPrevious, at: "11:00")
        let model = launch()
        _ = try read(model, at: now)
        model.wasOnScreen(.checkSchedule)
        baby.sleepWakeMinutes = 435
        XCTAssertNotEqual(try read(model, at: now).now.notice, .checkSchedule)
        (baby.sleepWakeMinutes, baby.sleepBedtimeMinutes) = (nil, 1215)
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .checkSchedule)
    }

    func testTheOnboardingsMarkMeansNoAsk() throws {
        let (_, now) = try seed(.updatedFromPrevious, at: "11:00")
        settings.markScheduleCheckDone()
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .checkSchedule)
    }

    /// What was kept for one profile does not show on the next.
    func testANewProfileStartsWithNothingKept() throws {
        let (_, now) = try seed(.updatedFromPrevious, at: "11:00")
        let model = launch()
        _ = try read(model, at: now)
        model.wasOnScreen(.checkSchedule)
        try empty()
        model.refresh(now: now)
        XCTAssertNil(model.reading)
        try seed(.updatedFromPrevious, at: "11:00")
        XCTAssertNotEqual(try read(model, at: now).now.notice, .checkSchedule)
    }

    // MARK: The end of Premium

    /// Told once, as the new age is: marked on screen, kept until closed.
    func testTheEndOfPremiumIsToldOnce() throws {
        let (_, now) = try seed(.dayOnPlan, at: "08:00")
        settings.markScheduleCheckDone()
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .lapse, "nothing ended")
        settings.setLapseNoticeDue(true)
        let first = launch()
        XCTAssertEqual(try read(first, at: now).now.notice, .lapse)
        XCTAssertEqual(try read(launch(), at: now).now.notice, .lapse, "read, but never on screen")

        first.wasOnScreen(.lapse)
        XCTAssertFalse(settings.isLapseNoticeDue)
        XCTAssertEqual(try read(first, at: now).now.notice, .lapse, "it stays until it is closed")
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .lapse, "the second launch")

        first.close(.lapse, now: now)
        XCTAssertNotEqual(first.reading?.now.notice, .lapse)
    }

    func testACloseAloneTellsTheEndOfPremiumOnce() throws {
        let (_, now) = try seed(.dayOnPlan, at: "08:00")
        settings.markScheduleCheckDone()
        settings.setLapseNoticeDue(true)
        let first = launch()
        _ = try read(first, at: now)
        first.close(.lapse, now: now)
        XCTAssertNotEqual(first.reading?.now.notice, .lapse)
        XCTAssertNotEqual(try read(launch(), at: now).now.notice, .lapse)
    }

    /// Only the table's plan has an end of Premium to tell, also while the
    /// fitted one has no full day to read yet.
    func testAFittedPlanHasNoEndOfPremium() throws {
        settings.markScheduleCheckDone()
        settings.setLapseNoticeDue(true)
        for scenario in [SeedScenario.rhythmDays7, .rhythmDays0] {
            let store = try SeededStore(scenario, at: "2026-11-30T18:00:00")
            func notice(_ mode: SleepPlanMode) throws -> SleepNotice? {
                let model = HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                                           mode: { mode })
                model.refresh(now: store.now)
                return try XCTUnwrap(model.reading).now.notice
            }
            XCTAssertNotEqual(try notice(.fitted), .lapse, "\(scenario)")
            XCTAssertEqual(try notice(.table), .lapse, "\(scenario)")
        }
    }

    // MARK: A new age

    private static let eves: [SeedScenario] = [.age3m, .age4m, .age6m, .age12m, .age18m, .age24m]

    func testANewAgeIsToldOnceAndOnlyWhereThePlanChanges() throws {
        var told: [Int] = []
        for scenario in Self.eves {
            let (baby, eve) = try seed(scenario, at: "11:00")
            let day = try nextDay(eve)
            let first = launch()
            let before = try read(first, at: eve)
            if case .newAge? = before.now.notice { XCTFail("\(scenario): the eve") }
            let month = before.age.month

            let reading = try read(first, at: day)
            let step = SleepNewAge.step(referenceMonth: month, currentMonth: month + 1) {
                baby.sleepSchedule(correctedAgeMonths: $0)
            }
            if case .newAge(let shown)? = reading.now.notice {
                XCTAssertEqual(shown, step)
                told.append(shown.month)
                XCTAssertEqual(settings.newAgeReference(babyID: baby.id), month, "not marked by a reading")
                first.wasOnScreen(.newAge(shown))
                XCTAssertEqual(settings.newAgeReference(babyID: baby.id), month + 1)
                XCTAssertEqual(try read(first, at: day).now.notice, .newAge(shown), "it stays until it is closed")
                XCTAssertNotEqual(try read(launch(), at: day).now.notice, .newAge(shown), "the second launch")
                first.close(.newAge(shown), now: day)
                XCTAssertNotEqual(first.reading?.now.notice, .newAge(shown))
            } else {
                let silent = step.map { !$0.changed && $0.moveBedtimeTo == nil } ?? false
                var misfits = false
                if case .scheduleMisfit? = reading.now.notice { misfits = true }
                XCTAssertTrue(silent || misfits, "\(scenario)")
            }
            try empty()
        }
        XCTAssertFalse(told.isEmpty)
    }

    /// Left open on screen into the next age: it compares with the same
    /// earlier plan, and the newer age is marked too.
    func testAnOpenMessageGrowsIntoTheNextAge() throws {
        let (baby, eve) = try seed(.age4m, at: "11:00")
        let model = launch()
        _ = try read(model, at: eve)
        let day = try nextDay(eve)
        guard case .newAge(let four)? = try read(model, at: day).now.notice else { return XCTFail("no message") }
        model.wasOnScreen(.newAge(four))
        let later = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 70, to: day))
        guard case .newAge(let six)? = try read(model, at: later).now.notice else { return XCTFail("no message") }
        XCTAssertEqual(six.month, 6)
        XCTAssertEqual(six.before, four.before)
        model.wasOnScreen(.newAge(six))
        XCTAssertEqual(settings.newAgeReference(babyID: baby.id), 6)
        XCTAssertEqual(try read(model, at: later).now.notice, .newAge(six))
    }

    /// The schedule's fit is asked first and reads the same plan, so a
    /// message on screen always has a change and never a bedtime to move.
    func testANewAgeOnScreenHasChangesAndNoMove() throws {
        let (baby, now) = try seed(.dayOnPlan, at: "11:00")
        let today = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: now)).today
        var seen = 0
        for reference in 0...23 {
            for month in (reference + 1)...36 {
                for bedtime in stride(from: 1080, through: 1410, by: 30) {
                    baby.sleepBedtimeMinutes = bedtime
                    let fresh = UUID()
                    settings.startNewAgeReference(babyID: fresh, month: reference)
                    let read = settings.readNow(today: today, babyID: fresh, correctedMonth: month,
                                                schedule: { baby.sleepSchedule(correctedAgeMonths: $0) }, fit: nil)
                    guard case .newAge(let step)? = read.notice else { continue }
                    seen += 1
                    XCTAssertTrue(step.changed, "\(reference) to \(month), \(bedtime)")
                    XCTAssertNil(step.moveBedtimeTo, "\(reference) to \(month), \(bedtime)")
                }
            }
        }
        XCTAssertGreaterThan(seen, 0)
    }

    // MARK: The bedtime's move

    func testTheFitNoticesMoveSavesTheBedtimeItNames() throws {
        let (baby, now) = try seed(.scheduleUnfittable, at: "11:00")
        let model = launch()
        let reading = try read(model, at: now)
        XCTAssertEqual(reading.notice?.action, .moveBedtime(1335))
        XCTAssertNil(reading.notice?.control, "it leaves only when the schedule fits")

        model.moveBedtime(to: 1335, now: now)
        XCTAssertEqual(SleepScheduleEdit.Saved(baby), .init(wakeMinutes: 420, bedtimeMinutes: 1335))
        XCTAssertFalse(context.hasChanges)
        if case .scheduleMisfit? = model.reading?.now.notice { XCTFail("the schedule fits now") }
        XCTAssertEqual(model.reading?.schedule.bedtimeMinutes, 1335)
    }

    /// Also where it is the default, and where the age changed after the
    /// button was drawn; the wake time is not made the parent's.
    func testAMoveToTheDefaultMakesItTheParents() throws {
        let (baby, now) = try seed(.updatedFromPrevious, at: "11:00")
        let model = launch()
        let named = try read(model, at: now).schedule.bedtimeMinutes
        let older = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: 8, to: now))
        model.moveBedtime(to: named, now: older)
        XCTAssertEqual(SleepScheduleEdit.Saved(baby), .init(bedtimeMinutes: named))
        let schedule = try XCTUnwrap(model.reading).schedule
        XCTAssertTrue(schedule.bedtimeIsSet)
        XCTAssertFalse(schedule.wakeIsSet)
        XCTAssertEqual(schedule.bedtimeMinutes, named)
        XCTAssertNotEqual(SleepUsualTable.row(month: 14)?.defaultBedtime, named, "the default had moved")
    }

    /// Times the schedule screen holds in another tab give way to the move.
    func testAMoveOnHomeDropsTheTimesHeldOnTheScheduleScreen() throws {
        let (baby, now) = try seed(.scheduleUnfittable, at: "11:00")
        let held = SleepScheduleEdit.Held(times: [.wake: 400], over: SleepScheduleEdit.Saved(baby))
        XCTAssertEqual(held.times(over: SleepScheduleEdit.Saved(baby)), [.wake: 400])
        let model = launch()
        _ = try read(model, at: now)
        model.moveBedtime(to: 1335, now: now)
        XCTAssertEqual(held.times(over: SleepScheduleEdit.Saved(baby)), [:])
    }

    func testAMoveDrawnForAnotherProfileChangesNothing() throws {
        let (_, now) = try seed(.scheduleUnfittable, at: "11:00")
        let model = launch()
        _ = try read(model, at: now)
        try empty()
        let (next, _) = try seed(.dayOnPlan, at: "11:00")
        model.moveBedtime(to: 1335, now: now)
        XCTAssertEqual(next.sleepBedtimeMinutes, 1170)
        XCTAssertEqual(model.reading?.babyID, next.id)
    }

    // MARK: Hints and missing sleeps

    func testTheMenuHidesAHintForTodayOrForGood() throws {
        let (_, now) = try seed(.napOverlong, at: "11:40")
        let model = launch()
        let reading = try read(model, at: now)
        XCTAssertEqual(reading.notice?.id, SleepHint.Kind.sleepingLonger.rawValue)
        XCTAssertEqual(reading.notice?.control, .hintMenu(.sleepingLonger))

        model.hideForToday(.sleepingLonger, now: now)
        XCTAssertNotEqual(model.reading?.notice?.id, SleepHint.Kind.sleepingLonger.rawValue)
        XCTAssertTrue(settings.isDismissed(SleepHint.Kind.sleepingLonger.rawValue, on: now))
        XCTAssertFalse(try settings.isDismissed(SleepHint.Kind.sleepingLonger.rawValue,
                                                on: nextDay(now)))
        XCTAssertEqual(settings.hiddenHints, [])

        model.turnOff(.sleepingLonger, now: now)
        XCTAssertEqual(settings.hiddenHints, [SleepHint.Kind.sleepingLonger.rawValue])
    }

    // MARK: The day's report

    /// What Home keeps for the analytics report: the card's state and the
    /// feeding line's kind, read with the card; a hint's dismissal and how.
    func testHomeKeepsTheCardsStateTheFeedingLineAndADismissal() throws {
        let (baby, now) = try seed(.napOverlong, at: "11:40")
        let model = launch()
        let bare = try read(model, at: now)
        XCTAssertEqual(bare.dayPlanUses, [.cardSeen(.init(bare.now.card.state))])
        for time in ["06:40", "08:50", "10:30"] { try feed(baby, at: time) }
        let fed = try read(model, at: now)
        let line = try XCTUnwrap(fed.feeding)
        XCTAssertEqual(fed.dayPlanUses, [.cardSeen(.init(fed.now.card.state)), .feedingLineShown(.init(line))])
        XCTAssertEqual(uses, [], "reading keeps nothing; the screen in front does")
        XCTAssertEqual(fed.dayPlanUses(at: now), fed.dayPlanUses)
        XCTAssertEqual(fed.dayPlanUses(at: try nextDay(now)), [], "last night's reading is not today's")

        model.hideForToday(.sleepingLonger, now: now)
        model.turnOff(.sleepingLonger, now: now)
        XCTAssertEqual(uses, [.hintDismissed(.sleepingLonger, .today), .hintDismissed(.sleepingLonger, .forGood)])
    }

    /// "Move Bedtime" changes the bedtime from Home, once: the same time again
    /// saves nothing and keeps nothing.
    func testAMoveKeepsABedtimeChangedFromHome() throws {
        let (_, now) = try seed(.scheduleUnfittable, at: "11:00")
        let model = launch()
        _ = try read(model, at: now)
        model.moveBedtime(to: 1335, now: now)
        model.moveBedtime(to: 1335, now: now)
        XCTAssertEqual(uses, [.scheduleChanged(.bedtime, .home)])
    }

    func testTheMissingSleepsNoticeStaysClosedForTheDay() throws {
        // The nap ended at 10:45: past 15:15 the day is abandoned, and the
        // card asks for the sleep itself only from 19:30.
        let (_, now) = try seed(.dayAbandoned, at: "16:00")
        let model = launch()
        XCTAssertEqual(try read(model, at: now).now.notice, .addSleeps)
        XCTAssertEqual(model.reading?.notice?.action, .addSleep)
        model.close(.addSleeps, now: now)
        XCTAssertNotEqual(model.reading?.now.notice, .addSleeps)
        XCTAssertNotEqual(try read(launch(), at: now.addingTimeInterval(600)).now.notice, .addSleeps)
        XCTAssertTrue(settings.cardMemory(on: now).accuracyClosed)
        XCTAssertFalse(try settings.cardMemory(on: nextDay(now)).accuracyClosed)
    }

    // MARK: The card's buttons

    func testPutDownNowPlansTheNapFromTheTap() throws {
        let (_, now) = try seed(.napMissed, at: "11:00")
        let model = launch()
        XCTAssertEqual(try read(model, at: now).card.action, .putDown)
        model.putDown(now: now)
        let reading = try XCTUnwrap(model.reading)
        XCTAssertEqual(reading.now.card.next, .nap(startMinutes: 660, overdue: true))
        XCTAssertNil(reading.card.action)
        XCTAssertNil(reading.card.line)
        XCTAssertEqual(settings.putDown(at: now),
                       SleepPutDown(at: now, lastSleepEnd: reading.now.today.lastFinished?.end))
        XCTAssertNotNil(reading.now.today.lastFinished?.end)
    }

    /// The button on screen can be older than what the tap finds.
    func testATapWithNoButtonToOfferStoresNothing() throws {
        let (baby, now) = try seed(.napMissed, at: "11:00")
        let model = launch()
        XCTAssertEqual(try read(model, at: now).card.action, .putDown)
        let nap = SleepEntry(startTime: now, type: .nap)
        nap.baby = baby
        context.insert(nap)
        try context.save()
        model.putDown(now: now)
        XCTAssertNil(settings.putDown(at: now))
        XCTAssertEqual(model.reading?.now.card.state, .sleepRunning, "read again")

        context.delete(nap)
        try context.save()
        model.putDown(now: now)
        model.putDown(now: now.addingTimeInterval(120))
        XCTAssertEqual(settings.putDown(at: now.addingTimeInterval(120))?.at, now, "2 minutes late is no offer")
        model.putDown(now: now.addingTimeInterval(300))
        XCTAssertEqual(settings.putDown(at: now.addingTimeInterval(300))?.at, now.addingTimeInterval(300))
    }

    func testChangeToNightChangesOnlyTheNamedSleep() throws {
        let (_, now) = try seed(.dayNotStarted, at: "09:00")
        let model = launch()
        guard case .changeToNight(let id)? = try read(model, at: now).card.action else { return XCTFail("no action") }
        let named = try XCTUnwrap(TimerActions.sleep(id: id, in: context))
        named.location = .stroller
        try context.save()
        let others = try context.fetch(FetchDescriptor<SleepEntry>()).filter { $0.id != id }.map(SleepPiece.init)
        let (start, end) = (named.startTime, named.endTime)

        XCTAssertNil(model.changeToNight(id, now: now))
        XCTAssertEqual(named.type, .night)
        XCTAssertEqual(named.location, .stroller)
        XCTAssertEqual(named.startTime, start)
        XCTAssertEqual(named.endTime, end)
        let after = try context.fetch(FetchDescriptor<SleepEntry>()).filter { $0.id != id }.map(SleepPiece.init)
        XCTAssertEqual(Set(after.map(\.id)), Set(others.map(\.id)))
        for piece in others { XCTAssertTrue(after.contains(piece)) }
        XCTAssertNotEqual(model.reading?.now.card.state, .dayNotStarted)
    }

    func testARefusedChangeToNightSaysWhyAndSavesNothing() throws {
        let (_, now) = try seed(.dayNotStarted, at: "09:00")
        let model = launch()
        guard case .changeToNight(let id)? = try read(model, at: now).card.action else { return XCTFail("no action") }
        let named = try XCTUnwrap(TimerActions.sleep(id: id, in: context))
        let other = SleepEntry(startTime: named.startTime.addingTimeInterval(3600), type: .nap)
        other.endTime = named.startTime.addingTimeInterval(7200)
        context.insert(other)
        try context.save()
        guard case .overlap(let piece, _)? = model.changeToNight(id, now: now) else { return XCTFail("not refused") }
        XCTAssertEqual(piece.id, other.id)
        XCTAssertEqual(named.type, .nap)

        context.delete(named)
        try context.save()
        XCTAssertNil(model.changeToNight(id, now: now), "a deleted sleep is no problem to show")
    }

    /// Only the answer to a question that a stop raised leaves it out.
    func testChangeToNightIsRefusedForASleepThatRunsOverIt() throws {
        let (_, now) = try seed(.dayNotStarted, at: "09:00")
        let model = launch()
        guard case .changeToNight(let id)? = try read(model, at: now).card.action else { return XCTFail("no action") }
        let named = try XCTUnwrap(TimerActions.sleep(id: id, in: context))
        let running = SleepEntry(startTime: named.startTime.addingTimeInterval(3600), type: .nap)
        context.insert(running)
        try context.save()
        XCTAssertEqual(model.changeToNight(id, now: now), .overlap(SleepPiece(running), .end))
        XCTAssertEqual(named.type, .nap)
    }
}
