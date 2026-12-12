import SwiftData
import XCTest
@testable import BabyBloom

/// The questions a saved sleep raises, the sheet that asks them, and
/// "Continue Timer". About six months old, on a 07:00 to 20:15 schedule: the
/// naps are planned at 09:00, then 12:22 to 13:55, and about 17:00.
@MainActor
final class SleepQuestionTests: XCTestCase {

    private typealias Question = SleepQuestions.Question

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    private var suite: UserDefaults!
    private var suiteName = ""
    private var settings: SleepPlanDeviceSettings!
    private var afterChangeCalls = 0
    private var savedAfterChange: (@MainActor () -> Void)!
    private var context: ModelContext!
    private var savedRecord: (@MainActor (AnalyticsEvent.DayPlanUse) -> Void)!
    private var uses: [AnalyticsEvent.DayPlanUse] = []

    override func setUp() async throws {
        savedRecord = DayPlanUsage.record
        uses = []
        DayPlanUsage.record = { [unowned self] in self.uses.append($0) }
        suiteName = "SleepQuestionTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        afterChangeCalls = 0
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = { [unowned self] in self.afterChangeCalls += 1 }
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        context = ModelContext(container)
    }

    override func tearDown() async throws {
        DayPlanUsage.record = savedRecord
        TimerActions.afterChange = savedAfterChange
        suite.removePersistentDomain(forName: suiteName)
        context = nil
    }

    // MARK: Helpers

    /// Today's, from its midnight.
    private func at(_ minutes: Int, seconds: Double = 0) -> Date { moment(0, minutes).addingTimeInterval(seconds) }

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
    }

    @discardableResult
    private func log(_ type: SleepEntry.SleepType, from start: Date, to end: Date?) throws -> SleepEntry {
        let entry = SleepEntry(startTime: start, type: type)
        entry.endTime = end
        context.insert(entry)
        try context.save()
        return entry
    }

    /// Four usual days, last night and today's first naps.
    /// - Parameter shortYesterday: each of yesterday's naps was 20 minutes.
    @discardableResult
    private func addDays(naps: Int, ageInDays: Int = 190, shortYesterday: Bool = false) throws -> Baby {
        let baby = Baby(name: "Mia", birthDate: moment(-ageInDays, 0), gender: .female, feedingType: .breast)
        baby.sleepWakeMinutes = 420
        baby.sleepBedtimeMinutes = 1215
        context.insert(baby)
        let usual = [(570, 645), (780, 870), (1005, 1035)]
        for day in -4 ... -1 {
            try log(.night, from: moment(day - 1, 1215), to: moment(day, 420))
            for (start, end) in usual {
                try log(.nap, from: moment(day, start),
                        to: moment(day, shortYesterday && day == -1 ? start + 20 : end))
            }
        }
        try log(.night, from: moment(-1, 1215), to: at(420))
        for (start, end) in usual.prefix(naps) { try log(.nap, from: at(start), to: at(end)) }
        return baby
    }

    private func questions(_ sleep: SleepEntry, _ time: SleepPlanReading.QuestionTime, now: Date) -> [Question] {
        SleepPlanReading.questions(about: sleep.id, after: time, in: context, settings: settings, now: now,
                                   calendar: Self.calendar)
    }

    /// What a nap running since `start` is asked about as it starts.
    private func atStart(_ start: Int, viaEarlier: Bool = false) throws -> [Question] {
        let sleep = try log(.nap, from: at(start), to: nil)
        defer { delete(sleep) }
        return questions(sleep, .start(viaEarlier: viaEarlier), now: at(start))
    }

    private func atStop(_ start: Int, _ end: Int) throws -> [Question] {
        let sleep = try log(.nap, from: at(start), to: at(end))
        defer { delete(sleep) }
        return questions(sleep, .stop, now: at(end))
    }

    private func delete(_ sleep: SleepEntry) {
        context.delete(sleep)
        try? context.save()
    }

    private func session(_ sleep: SleepEntry, _ time: SleepPlanReading.QuestionTime,
                         now: Date) throws -> SleepQuestionSession {
        try XCTUnwrap(SleepQuestionSession(about: sleep.id, after: time, settings: settings, now: now,
                                           calendar: Self.calendar, in: context))
    }

    private func topics(_ session: SleepQuestionSession) -> [Question.Topic] { session.items.map(\.id) }

    // MARK: At the start

    func testALateStartIsAskedAboutPastTheAgesThreshold() throws {
        XCTAssertEqual(try atStart(566), [], "no baby yet, so no plan")
        let baby = try addDays(naps: 0)
        XCTAssertEqual(try atStart(565), [])
        XCTAssertEqual(try atStart(566), [.fellAsleepEarlier(plannedStartMinutes: 540)])
        XCTAssertEqual(try atStart(566, viaEarlier: true), [])
        baby.sleepHintsOn = false
        try context.save()
        XCTAssertEqual(try atStart(566), [.fellAsleepEarlier(plannedStartMinutes: 540)], "hints off")
    }

    func testNapOrNightIsAskedAfterTheLastNapUpToTheHourBeforeBedtime() throws {
        let baby = try addDays(naps: 3)
        XCTAssertEqual(try atStart(1044), [], "the last nap's planned end is 17:25")
        XCTAssertEqual(try atStart(1045), [.napOrNight(napBedtimeMinutes: 1215)])
        XCTAssertEqual(try atStart(1154, viaEarlier: true), [.napOrNight(napBedtimeMinutes: 1215)])
        XCTAssertEqual(try atStart(1155), [])
        baby.sleepHintsOn = false
        try context.save()
        XCTAssertEqual(try atStart(1045), [.napOrNight(napBedtimeMinutes: 1215)], "hints off")
    }

    /// Without this sleep the plan has an early bedtime, 19:15; with it as a
    /// nap, bedtime is the schedule's again.
    func testTheNapBedtimeIsReadWithTheNap() throws {
        try addDays(naps: 2)
        let before = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: at(1100),
                                                    calendar: Self.calendar))
        XCTAssertEqual(before.plan.bedtimeMinutes, 1155)
        XCTAssertEqual(try atStart(1100), [.napOrNight(napBedtimeMinutes: 1215)])
    }

    /// Given after midnight, the start is still read by its own day. That
    /// day's bedtime is earlier, for too little sleep the day before.
    func testAStartGivenTheNextDayHasItsOwnDaysBedtime() throws {
        try addDays(naps: 2, shortYesterday: true)
        let sleep = try log(.nap, from: at(1100), to: nil)
        let now = moment(1, 10)
        let nextDay = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: now,
                                                     calendar: Self.calendar))
        XCTAssertEqual(nextDay.plan.bedtimeMinutes, 1215)
        XCTAssertEqual(questions(sleep, .start(viaEarlier: true), now: now),
                       [.napOrNight(napBedtimeMinutes: 1196)])
    }

    func testALateStartInTheEveningGapRaisesBoth() throws {
        try addDays(naps: 2)
        let both = try atStart(1060)
        XCTAssertEqual(both.map(\.topic), [.start, .type])
        XCTAssertEqual(both.first, .fellAsleepEarlier(plannedStartMinutes: 1012))
        XCTAssertEqual(try atStart(1060, viaEarlier: true).map(\.topic), [.type])
    }

    func testANightRaisesNoQuestion() throws {
        try addDays(naps: 3)
        let running = try log(.night, from: at(1100), to: nil)
        XCTAssertEqual(questions(running, .start(viaEarlier: false), now: at(1100)), [])
        XCTAssertEqual(questions(running, .stop, now: at(1100)), [], "not stopped")
        running.endTime = moment(1, 30)
        XCTAssertEqual(questions(running, .stop, now: moment(1, 30)), [])
        XCTAssertEqual(questions(running, .start(viaEarlier: false), now: moment(1, 30)), [], "not running")
    }

    func testADayWithoutNapsAsksNothingAtTheStart() throws {
        try addDays(naps: 0, ageInDays: 1500)
        let reading = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: at(1100),
                                                     calendar: Self.calendar))
        XCTAssertTrue(reading.plan.base.isNightOnly)
        XCTAssertEqual(try atStart(1100), [])
        XCTAssertEqual(SleepPlanReading.startType(at: at(1100), in: context, calendar: Self.calendar), .nap)
    }

    // MARK: At the stop

    /// The first nap's plan is 62 minutes, the age's short nap 40.
    func testAStopAsksAboutANapFarFromItsPlan() throws {
        let baby = try addDays(naps: 0)
        for hintsOn in [true, false] {
            baby.sleepHintsOn = hintsOn
            try context.save()
            XCTAssertEqual(try atStop(570, 609), [.wokeEarly])
            XCTAssertEqual(try atStop(570, 610), [])
            XCTAssertEqual(try atStop(570, 646), [])
            XCTAssertEqual(try atStop(570, 647), [.confirmWake(.overPlan)])
        }
    }

    /// A fourth nap has no plan: only the age's lengths count.
    func testAStopOfAnUnplannedNapAsksByTheAgeAlone() throws {
        try addDays(naps: 3)
        XCTAssertEqual(try atStop(1110, 1149), [.wokeEarly])
        XCTAssertEqual(try atStop(1110, 1150), [])
        XCTAssertEqual(try atStop(1110, 1260), [])
        XCTAssertEqual(try atStop(1110, 1261), [.confirmWake(.overLongest)])
    }

    /// The plan counts the two as one nap, so the second has no length of
    /// its own to pass.
    func testANapThatContinuesTheOneBeforeHasNoPlanOfItsOwn() throws {
        try addDays(naps: 0)
        try log(.nap, from: at(570), to: at(640))
        XCTAssertEqual(try atStop(640, 755), [])
        XCTAssertEqual(try atStop(641, 756), [.confirmWake(.overPlan)])
    }

    func testANapPastMidnightIsAskedAbout() throws {
        try addDays(naps: 3)
        XCTAssertEqual(try atStop(1110, 1439), [.confirmWake(.overLongest)])
        XCTAssertEqual(try atStop(1110, 1440), [.confirmWake(.overLongest), .logAsNight])
        XCTAssertEqual(try atStop(1380, 1500), [.logAsNight])
    }

    /// "Woke early" has nothing to ask once its other answer is gone.
    func testAShortNapIsAskedAboutWhileItCanBeContinued() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(590))
        XCTAssertEqual(questions(sleep, .stop, now: at(710)), [.wokeEarly])
        XCTAssertEqual(questions(sleep, .stop, now: at(711)), [])
        let other = try log(.nap, from: at(700), to: nil)
        XCTAssertEqual(questions(sleep, .stop, now: at(705)), [])
        delete(other)
        XCTAssertEqual(questions(sleep, .stop, now: at(705)), [.wokeEarly])
    }

    /// Two hours passed on the day Lisbon's clocks skip one: the two clock
    /// times are three hours apart, over the age's longest nap.
    func testANapsLengthIsNotTheDifferenceOfTwoClockTimes() throws {
        let lisbon = try XCTUnwrap(TimeZone(identifier: "Europe/Lisbon"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = lisbon
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 30)))
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 3, minute: 30)))
        let born = try XCTUnwrap(calendar.date(byAdding: .day, value: -190, to: start))
        context.insert(Baby(name: "Mia", birthDate: born, gender: .female, feedingType: .breast))
        let sleep = try log(.nap, from: start, to: end)
        func asked() -> [Question] {
            SleepPlanReading.questions(about: sleep.id, after: .stop, in: context, settings: settings,
                                       now: sleep.endTime ?? end, calendar: calendar)
        }
        XCTAssertEqual(SleepQuestions.minutes(of: SleepPiece(sleep)), 120)
        XCTAssertEqual(asked(), [])
        sleep.endTime = end.addingTimeInterval(3600)
        try context.save()
        XCTAssertEqual(asked(), [.confirmWake(.overLongest)], "three hours did pass")
    }

    // MARK: Which sleep can be continued

    func testOnlyTheNewestSleepOfTheLastTwoHoursCanBeContinued() {
        func nap(_ start: Int, _ end: Int?) -> SleepPiece {
            SleepPiece(start: at(start), end: end.map { at($0) }, type: .nap)
        }
        let (old, last) = (nap(500, 560), nap(570, 600))
        XCTAssertNil(SleepContinue.candidate(among: [], now: at(600)))
        XCTAssertEqual(SleepContinue.candidate(among: [last, old], now: at(600)), last)
        XCTAssertEqual(SleepContinue.candidate(among: [old, last], now: at(720)), last)
        XCTAssertNil(SleepContinue.candidate(among: [old, last], now: at(720, seconds: 1)))
        XCTAssertNil(SleepContinue.candidate(among: [last], now: at(599)), "an end ahead of the clock")
        XCTAssertNil(SleepContinue.candidate(among: [old, last, nap(400, nil)], now: at(610)), "one runs")
        XCTAssertNil(SleepContinue.candidate(among: [nap(500, 600), nap(550, 560)], now: at(610)),
                     "continued, it would run over the one inside it")
    }

    // MARK: Continue Timer

    func testAContinuedSleepRunsFromItsOwnStart() throws {
        try addDays(naps: 2)
        let sleep = try log(.night, from: at(1000, seconds: 12), to: at(1040))
        sleep.location = SleepEntry.SleepLocation.allCases.last
        let (start, place) = (sleep.startTime, sleep.location)
        afterChangeCalls = 0

        XCTAssertFalse(TimerActions.continueSleep(id: sleep.id, settings: settings, now: at(1161), in: context))
        XCTAssertFalse(TimerActions.continueSleep(id: UUID(), settings: settings, now: at(1041), in: context))
        XCTAssertNotNil(sleep.endTime)
        XCTAssertNil(settings.continuedSleepID)
        XCTAssertEqual(afterChangeCalls, 0)

        var storedBeforeTheChange: UUID?
        TimerActions.afterChange = { [unowned self] in
            self.afterChangeCalls += 1
            storedBeforeTheChange = self.settings.continuedSleepID
        }
        XCTAssertTrue(TimerActions.continueSleep(id: sleep.id, settings: settings, now: at(1160), in: context))
        XCTAssertTrue(sleep.isActive)
        XCTAssertEqual(sleep.startTime, start)
        XCTAssertEqual(sleep.type, .night)
        XCTAssertEqual(sleep.location, place)
        XCTAssertEqual(afterChangeCalls, 1)
        XCTAssertEqual(storedBeforeTheChange, sleep.id)

        XCTAssertFalse(TimerActions.continueSleep(id: sleep.id, settings: settings, now: at(1160), in: context))
        XCTAssertEqual(afterChangeCalls, 1, "it runs already")
    }

    func testAStoppedSleepsTypeIsCheckedAndARunningOneKeepsIts() throws {
        let sleep = try log(.nap, from: at(570), to: at(600))
        let other = try log(.nap, from: at(590), to: at(620))
        let overlap = SleepRecordProblem.overlap(SleepPiece(other), .end)
        func change(to type: SleepEntry.SleepType) -> SleepRecordProblem? {
            TimerActions.setType(type, ofStopped: sleep.id, now: at(700), in: context)
        }
        afterChangeCalls = 0
        XCTAssertNil(change(to: .nap))
        XCTAssertEqual(afterChangeCalls, 0, "the type it has")
        XCTAssertEqual(change(to: .night), overlap)
        XCTAssertEqual(sleep.type, .nap)
        XCTAssertEqual(afterChangeCalls, 0)

        delete(other)
        XCTAssertNil(change(to: .night))
        XCTAssertEqual(sleep.type, .night)
        XCTAssertEqual(afterChangeCalls, 1)
        sleep.endTime = nil
        XCTAssertNil(change(to: .nap))
        XCTAssertEqual(sleep.type, .night)
        XCTAssertEqual(afterChangeCalls, 1)
    }

    func testOnlyTheLastContinuedSleepIsNotCountedAgain() {
        let (first, second) = (UUID(), UUID())
        XCTAssertTrue(settings.countsStop(of: first))
        settings.setContinuedSleep(first)
        XCTAssertFalse(settings.countsStop(of: first))
        XCTAssertTrue(settings.countsStop(of: second))
        settings.setContinuedSleep(second)
        XCTAssertFalse(SleepPlanDeviceSettings(defaults: suite).countsStop(of: second))
    }

    /// Home offers it from the same reading as its card.
    func testTheReadingHasTheSleepThatCanBeContinued() throws {
        try addDays(naps: 1)
        func continuable(at minutes: Int) -> SleepPiece? {
            SleepPlanReading(in: context, settings: settings, now: at(minutes), calendar: Self.calendar)?.continuable
        }
        XCTAssertEqual(continuable(at: 765)?.start, at(570))
        XCTAssertNil(continuable(at: 766))
        try log(.nap, from: at(700), to: nil)
        XCTAssertNil(continuable(at: 705))
    }

    // MARK: A stop from a Live Activity

    private func later(_ now: Date) -> SleepQuestionSession? {
        .afterLiveActivityStop(settings: settings, now: now, calendar: Self.calendar, in: context)
    }

    private func keepStop(_ sleep: SleepEntry) {
        settings.setStopToCheck(SleepStopToCheck(SleepPiece(sleep)))
    }

    func testAStopFromALiveActivityIsAskedAboutOnce() throws {
        try addDays(naps: 0)
        XCTAssertNil(later(at(660)))
        // Fractions of a second, as the clock gives them.
        let sleep = try log(.nap, from: at(570, seconds: 0.123456), to: at(650, seconds: 0.654321))
        XCTAssertNil(SleepStopToCheck(SleepPiece(start: at(570), end: nil, type: .nap)), "still running")
        keepStop(sleep)
        XCTAssertEqual(settings.stopToCheck, SleepStopToCheck(SleepPiece(sleep)))
        let keys = try XCTUnwrap(suite.persistentDomain(forName: suiteName)).keys
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix(SleepPlanDeviceSettings.keyPrefix) }, "\(keys)")

        let asked = try XCTUnwrap(later(at(700)))
        XCTAssertEqual(topics(asked), [.wake])
        XCTAssertTrue(asked.namesRecord)
        XCTAssertFalse(asked.owesReviewPrompt)
        XCTAssertNil(settings.stopToCheck)
        XCTAssertNil(later(at(700)))
    }

    func testAStopTooOldOrAheadOfTheClockIsDropped() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        keepStop(sleep)
        XCTAssertNotNil(later(at(770)), "two hours")
        for now in [at(771), at(649)] {
            keepStop(sleep)
            XCTAssertNil(later(now))
            XCTAssertNil(settings.stopToCheck)
        }
    }

    func testAStopWhoseRecordHasChangedIsDropped() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        keepStop(sleep)
        sleep.endTime = at(651)
        XCTAssertNil(later(at(700)), "changed")
        keepStop(sleep)
        sleep.endTime = nil
        XCTAssertNil(later(at(700)), "continued")
        sleep.endTime = at(650)
        keepStop(sleep)
        delete(sleep)
        XCTAssertNil(later(at(700)), "deleted")
    }

    func testANewerStopReplacesTheOneBefore() throws {
        try addDays(naps: 0)
        let first = try log(.nap, from: at(570), to: at(650))
        let second = try log(.nap, from: at(670), to: at(690))
        keepStop(first)
        keepStop(second)
        XCTAssertEqual(later(at(700))?.sleep.id, second.id)
        settings.setStopToCheck(SleepStopToCheck(SleepPiece(first)))
        settings.setStopToCheck(nil)
        XCTAssertNil(settings.stopToCheck)
    }

    // MARK: The answers

    func testBothAnswersAreSavedOneAfterTheOther() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060, seconds: 30), to: nil)
        let now = at(1062)
        let asked = try session(sleep, .start(viaEarlier: false), now: now)
        XCTAssertEqual(topics(asked), [.start, .type])

        asked.save(at(1055), now: now, in: context)
        XCTAssertEqual(sleep.startTime, at(1055))
        XCTAssertEqual(asked.items.map(\.answer), [.start(at(1055)), nil])
        XCTAssertEqual(asked.sleep.start, at(1055))
        XCTAssertFalse(asked.isFinished)

        // The second tap of a double tap.
        asked.choose(.night, now: now, in: context)
        XCTAssertEqual(sleep.type, .nap)
        asked.release()
        asked.choose(.night, now: now, in: context)
        XCTAssertEqual(sleep.type, .night)
        XCTAssertTrue(asked.isFinished)
    }

    /// Each answer is kept once for the day's report: which question, and a
    /// time changed or kept, or nap or night; never the time. A double tap
    /// and a refused answer keep nothing.
    func testEachAnswerIsKeptOnceWithoutItsTime() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060, seconds: 30), to: nil)
        let asked = try session(sleep, .start(viaEarlier: false), now: at(1062))
        asked.save(at(1055), now: at(1062), in: context)
        asked.choose(.night, now: at(1062), in: context)
        asked.release()
        asked.choose(.night, now: at(1062), in: context)
        XCTAssertEqual(uses, [.questionAnswered(.start, .timeChanged), .questionAnswered(.type, .night)])
    }

    func testAKeptTimeIsKeptAndARefusedOneIsNot() throws {
        try addDays(naps: 0)
        let kept = try log(.nap, from: at(570, seconds: 12), to: at(650, seconds: 34))
        let stop = try session(kept, .stop, now: at(652))
        stop.save(at(660), now: at(652), in: context)
        XCTAssertEqual(uses, [], "a refused time is no answer")
        stop.save(at(650), now: at(652), in: context)
        XCTAssertEqual(uses, [.questionAnswered(.wake, .timeKept)])
    }

    func testANapAnswerKeepsTheOtherQuestion() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060), to: nil)
        let asked = try session(sleep, .start(viaEarlier: false), now: at(1062))
        afterChangeCalls = 0
        asked.choose(.nap, now: at(1062), in: context)
        XCTAssertEqual(asked.items.map(\.answer), [nil, .type(.nap)])
        XCTAssertEqual(afterChangeCalls, 0, "a nap already")
        XCTAssertFalse(asked.isFinished)
    }

    /// 17:10 is inside the last nap's slot, so the sleep is a nap.
    func testAnAnswerDropsAQuestionThatNoLongerApplies() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060), to: nil)
        let asked = try session(sleep, .start(viaEarlier: false), now: at(1062))
        asked.save(at(1030), now: at(1062), in: context)
        XCTAssertEqual(sleep.startTime, at(1030))
        XCTAssertTrue(asked.isFinished)
        XCTAssertEqual(topics(asked), [.start, .type], "the sheet keeps its content while it closes")
    }

    func testTheTimeItAlreadyHasKeepsItsSeconds() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570, seconds: 12), to: at(650, seconds: 34))
        let asked = try session(sleep, .stop, now: at(652))
        afterChangeCalls = 0
        asked.save(at(650), now: at(652), in: context)
        XCTAssertEqual(sleep.endTime, at(650, seconds: 34))
        XCTAssertEqual(afterChangeCalls, 0)
        XCTAssertTrue(asked.isFinished)
    }

    func testARefusedTimeLeavesTheRecordAndTheQuestion() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        let asked = try session(sleep, .stop, now: at(652))
        asked.save(at(660), now: at(652), in: context)
        XCTAssertEqual(asked.problem, .futureTime(.end))
        XCTAssertTrue(asked.showsProblem)
        XCTAssertFalse(asked.isHeld)
        asked.save(nil, now: at(652), in: context)
        XCTAssertEqual(asked.problem, .skippedTime(.end))
        XCTAssertEqual(sleep.endTime, at(650))
        XCTAssertNil(asked.items.first?.answer)
        XCTAssertFalse(asked.isFinished)

        asked.save(at(640), now: at(652), in: context)
        XCTAssertEqual(sleep.endTime, at(640))
        XCTAssertEqual(sleep.startTime, at(570))
        XCTAssertTrue(asked.isFinished)
    }

    func testAStartInsideAnotherSleepIsRefused() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060), to: nil)
        let asked = try session(sleep, .start(viaEarlier: false), now: at(1062))
        asked.save(at(800), now: at(1062), in: context)
        guard case .overlap(_, .start)? = asked.problem else { return XCTFail("\(String(describing: asked.problem))") }
        XCTAssertEqual(sleep.startTime, at(1060))
        XCTAssertEqual(asked.items.map(\.answer), [nil, nil])
    }

    /// 241 minutes is over the age's sane nap, 4 hours.
    func testAConfirmedLengthSavesTheRefusedTime() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(700))
        let asked = try session(sleep, .stop, now: at(815))
        asked.save(at(811), now: at(815), in: context)
        XCTAssertEqual(asked.problem, .length(minutes: 241, .end))
        XCTAssertEqual(sleep.endTime, at(700))
        asked.showsProblem = false
        asked.confirmLength(now: at(817), in: context)
        XCTAssertEqual(sleep.endTime, at(811))
        XCTAssertTrue(asked.isFinished)
    }

    /// "Keep as Nap" is remembered for the day of the answer, so the card
    /// no longer reads the day as not started.
    func testAPastMidnightNapKeptAsANapIsRemembered() throws {
        try addDays(naps: 3)
        let sleep = try log(.nap, from: at(1110), to: at(1450))
        let asked = try session(sleep, .stop, now: at(1451))
        XCTAssertNil(settings.cardMemory(on: at(1451), calendar: Self.calendar).keptAsNap)
        asked.choose(.nap, now: at(1451), in: context)
        XCTAssertEqual(sleep.type, .nap)
        XCTAssertEqual(settings.cardMemory(on: at(1451), calendar: Self.calendar).keptAsNap, sleep.id)
        XCTAssertNil(settings.cardMemory(on: at(1100), calendar: Self.calendar).keptAsNap, "not the day before")
    }

    /// 16 months with no nap in the schedule: the wake question says why
    /// without naming a plan the day does not have.
    func testALongNapOnADayWithoutNapsAsksTheNightOnlyWake() throws {
        let baby = try addDays(naps: 0, ageInDays: 500)
        baby.sleepNapCountManual = 0
        try context.save()
        let reading = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: at(780),
                                                     calendar: Self.calendar))
        XCTAssertTrue(reading.plan.base.isNightOnly)
        let longest = try XCTUnwrap(reading.row).longestNap
        XCTAssertEqual(try atStop(780, 780 + longest), [])
        XCTAssertEqual(try atStop(780, 780 + longest + 1), [.confirmWake(.overLongestNightOnly)])
    }

    func testAPastMidnightNapBecomesTheNightAndAsksNothingElse() throws {
        try addDays(naps: 3)
        let sleep = try log(.nap, from: at(1110), to: at(1450))
        let asked = try session(sleep, .stop, now: at(1451))
        XCTAssertEqual(topics(asked), [.wake, .midnight])
        asked.choose(.night, now: at(1451), in: context)
        XCTAssertEqual(sleep.type, .night)
        XCTAssertTrue(asked.isFinished)
    }

    /// 930 minutes is over the age's sane night, 14 hours.
    func testARefusedTypeLeavesANapUntilItsLengthIsConfirmed() throws {
        try addDays(naps: 3)
        let sleep = try log(.nap, from: at(1110), to: at(2040))
        let kept = try session(sleep, .stop, now: at(2041))
        afterChangeCalls = 0
        kept.choose(.nap, now: at(2041), in: context)
        XCTAssertEqual(kept.items.first { $0.id == .midnight }?.answer, .type(.nap))
        XCTAssertEqual(afterChangeCalls, 0)

        let asked = try session(sleep, .stop, now: at(2041))
        asked.choose(.night, now: at(2041), in: context)
        XCTAssertEqual(asked.problem, .length(minutes: 930, .end))
        XCTAssertTrue(asked.showsProblem)
        XCTAssertFalse(asked.isHeld)
        XCTAssertEqual(asked.items.map(\.answer), [nil, nil])
        XCTAssertEqual(sleep.type, .nap)
        XCTAssertEqual(afterChangeCalls, 0)

        asked.showsProblem = false
        asked.confirmLength(now: at(2041), in: context)
        XCTAssertEqual(sleep.type, .night)
        XCTAssertEqual(sleep.endTime, at(2040))
        XCTAssertTrue(asked.isFinished)
    }

    // MARK: Answers with another sleep running

    /// The stop leaves the other timer out, so a changed wake time does too.
    func testAWakeTimeIsSavedWhileTheOtherOfTwoTimersRuns() throws {
        try addDays(naps: 0)
        let older = try log(.nap, from: at(540), to: nil)
        let sleep = try log(.nap, from: at(570), to: at(725))
        let asked = try session(sleep, .stop, now: at(726))
        XCTAssertEqual(topics(asked), [.wake])
        asked.save(at(700), now: at(726), in: context)
        XCTAssertNil(asked.problem)
        XCTAssertEqual(sleep.endTime, at(700))
        XCTAssertTrue(asked.isFinished)
        XCTAssertTrue(older.isActive)
    }

    func testATypeIsSavedWhileTheOtherOfTwoTimersRunsOnlyAsAnAnswer() throws {
        try addDays(naps: 3)
        let older = try log(.nap, from: at(1100), to: nil)
        let sleep = try log(.nap, from: at(1110), to: at(1450))
        let overlap = SleepRecordProblem.overlap(SleepPiece(older), .start)
        XCTAssertEqual(TimerActions.setType(.night, ofStopped: sleep.id, now: at(1451), in: context), overlap)
        let draft = SleepRecordDraft(id: sleep.id, start: at(1110), end: .at(at(1440)), type: .nap)
        XCTAssertEqual(TimerActions.save(draft, location: nil, lengthConfirmed: true, now: at(1451), in: context),
                       overlap)
        XCTAssertEqual(sleep.type, .nap)
        XCTAssertEqual(sleep.endTime, at(1450))

        let asked = try session(sleep, .stop, now: at(1451))
        XCTAssertEqual(topics(asked), [.wake, .midnight])
        asked.choose(.night, now: at(1451), in: context)
        XCTAssertNil(asked.problem)
        XCTAssertEqual(sleep.type, .night)
        XCTAssertTrue(asked.isFinished)
        XCTAssertTrue(older.isActive)
    }

    func testAFinishedRecordStillRefusesAnAnswer() throws {
        try addDays(naps: 3)
        try log(.nap, from: at(1100), to: nil)
        let sleep = try log(.nap, from: at(1110), to: at(1450))
        let inside = try log(.nap, from: at(1200), to: at(1230))
        let overlap = SleepRecordProblem.overlap(SleepPiece(inside), .end)
        let timed = try session(sleep, .stop, now: at(1451))
        timed.save(at(1440), now: at(1451), in: context)
        XCTAssertEqual(timed.problem, overlap)
        let typed = try session(sleep, .stop, now: at(1451))
        typed.choose(.night, now: at(1451), in: context)
        XCTAssertEqual(typed.problem, overlap)
        XCTAssertEqual(sleep.endTime, at(1450))
        XCTAssertEqual(sleep.type, .nap)
    }

    /// The stop did not leave that one out.
    func testASleepStartedAfterTheStopStillRefusesAWakeTimeInsideIt() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(725))
        let later = try log(.nap, from: at(730), to: nil)
        let asked = try session(sleep, .stop, now: at(740))
        asked.save(at(735), now: at(740), in: context)
        XCTAssertEqual(asked.problem, .overlap(SleepPiece(later), .end))
        XCTAssertEqual(sleep.endTime, at(725))
        asked.save(at(728), now: at(740), in: context)
        XCTAssertEqual(sleep.endTime, at(728))
        XCTAssertTrue(asked.isFinished)
    }

    func testAWakeMovedBeforeMidnightDropsTheQuestionAboutIt() throws {
        try addDays(naps: 3)
        let sleep = try log(.nap, from: at(1110), to: at(1450))
        let asked = try session(sleep, .stop, now: at(1451))
        // Under the length that has to be confirmed.
        asked.save(at(1300), now: at(1451), in: context)
        XCTAssertEqual(sleep.endTime, at(1300))
        XCTAssertTrue(asked.isFinished)
    }

    func testYesAwakeWritesNothing() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(590))
        let asked = try session(sleep, .stop, now: at(591))
        XCTAssertTrue(asked.canContinue)
        afterChangeCalls = 0
        asked.confirmAwake(now: at(591), in: context)
        XCTAssertEqual(sleep.endTime, at(590))
        XCTAssertEqual(afterChangeCalls, 0)
        XCTAssertTrue(asked.isFinished)
        XCTAssertFalse(asked.didContinue)
    }

    func testContinueTimerAlwaysClosesTheSheet() throws {
        try addDays(naps: 3)
        let sleep = try log(.nap, from: at(1110), to: at(1450))
        let asked = try session(sleep, .stop, now: at(1451))
        asked.continueTimer(now: at(1451), in: context)
        XCTAssertTrue(sleep.isActive)
        XCTAssertTrue(asked.didContinue)
        XCTAssertTrue(asked.isFinished)

        sleep.endTime = at(1450)
        let late = try session(sleep, .stop, now: at(1451))
        late.continueTimer(now: at(1600), in: context)
        XCTAssertFalse(sleep.isActive)
        XCTAssertFalse(late.didContinue)
        XCTAssertTrue(late.isFinished)
    }

    /// The wake question stays and loses "Continue Timer".
    func testAfterTwoHoursTheWakeCanStillBeChanged() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        let asked = try session(sleep, .stop, now: at(651))
        XCTAssertTrue(asked.canContinue)
        asked.refresh(now: at(771), in: context)
        XCTAssertFalse(asked.canContinue)
        XCTAssertEqual(topics(asked), [.wake])
        XCTAssertFalse(asked.isFinished)
    }

    func testAChangeMadeElsewhereDropsItsQuestion() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060), to: nil)
        let asked = try session(sleep, .start(viaEarlier: false), now: at(1062))
        TimerActions.setType(.night, ofRunning: sleep.id, in: context)
        asked.refresh(now: at(1062), in: context)
        XCTAssertTrue(asked.isFinished)

        sleep.type = .nap
        let second = try session(sleep, .start(viaEarlier: false), now: at(1062))
        delete(sleep)
        second.save(at(1050), now: at(1062), in: context)
        XCTAssertTrue(second.isFinished)
    }

    /// The save is heard before the answer is there.
    func testARefreshDuringItsOwnSaveKeepsTheAnswer() throws {
        try addDays(naps: 2)
        let now = at(1102)
        // At 18:20 no nap is late any more: only nap or night is asked.
        XCTAssertEqual(try atStart(1100).map(\.topic), [.type])
        let sleep = try log(.nap, from: at(1060), to: nil)
        let asked = try session(sleep, .start(viaEarlier: false), now: now)
        XCTAssertEqual(topics(asked), [.start, .type])
        TimerActions.afterChange = { [unowned self] in asked.refresh(now: now, in: self.context) }
        asked.save(at(1100), now: now, in: context)
        XCTAssertEqual(asked.items.first?.answer, .start(at(1100)))
        XCTAssertEqual(topics(asked), [.start, .type])
    }

    // MARK: After a save on a screen

    private struct Calls: Equatable {
        var logged = 0, notes = 0, flushes = 0
    }

    private var calls = Calls()

    private var review: ReviewPromptTrigger {
        ReviewPromptTrigger(note: { self.calls.notes += 1 }, flush: { self.calls.flushes += 1 },
                            isDeferred: false, logged: { _ in self.calls.logged += 1 })
    }

    private func logged(_ model: SleepLogModel, _ action: SleepLogAction, inSheet: Bool, now: Date) {
        model.logged(SleepLogAttempt(action: action, time: now), .saved, inSheet: inSheet,
                     review: inSheet ? review.deferred : review, settings: settings, now: now,
                     calendar: Self.calendar, in: context)
    }

    func testAStopWithAQuestionIsCountedAtOnceAndAsksForAReviewOnceItCloses() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        let model = SleepLogModel(hasAwakeTitle: true)
        logged(model, .wokeUp(SleepPiece(sleep)), inSheet: false, now: at(650))
        XCTAssertEqual(calls, Calls(logged: 1))
        XCTAssertNil(model.titleFocusDelay)
        XCTAssertTrue(model.isPresenting)

        // SwiftUI clears it before it reports the sheet as closed.
        model.question = nil
        XCTAssertFalse(model.isPresenting)
        model.questionClosed(review: review)
        XCTAssertEqual(calls, Calls(logged: 1, notes: 1, flushes: 1))
        XCTAssertNotNil(model.titleFocusDelay)
        model.questionClosed(review: review)
        XCTAssertEqual(calls.notes, 1, "asked once")
    }

    func testAQuestionRaisedInASheetWaitsForItToClose() throws {
        try addDays(naps: 2)
        let sleep = try log(.nap, from: at(1060), to: nil)
        let model = SleepLogModel()
        logged(model, .fellAsleep, inSheet: true, now: at(1062))
        XCTAssertNil(model.question)
        XCTAssertTrue(model.isPresenting)
        model.sheetClosed(review: review, now: at(1062), in: context)
        let asked = try XCTUnwrap(model.question)
        XCTAssertEqual(asked.sleep.id, sleep.id)
        XCTAssertEqual(topics(asked), [.type], "the parent picked the time")
        XCTAssertEqual(calls, Calls(), "a start counts nothing")
    }

    func testAQuestionThatNoLongerAppliesWhenItsSheetClosesIsNotShown() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        let model = SleepLogModel(hasAwakeTitle: true)
        logged(model, .wokeUp(SleepPiece(sleep)), inSheet: true, now: at(650))
        sleep.endTime = at(630)
        model.sheetClosed(review: review, now: at(651), in: context)
        XCTAssertNil(model.question)
        XCTAssertFalse(model.isPresenting)
        XCTAssertEqual(calls, Calls(logged: 1, notes: 1, flushes: 1))
        XCTAssertNotNil(model.titleFocusDelay)
    }

    func testAStopWithoutAQuestionAsksForAReviewAtOnce() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(630))
        let model = SleepLogModel()
        logged(model, .wokeUp(SleepPiece(sleep)), inSheet: false, now: at(630))
        XCTAssertEqual(calls, Calls(logged: 1, notes: 1, flushes: 1))
        XCTAssertFalse(model.isPresenting)
        XCTAssertNil(model.titleFocusDelay, "no title on this screen")

        logged(model, .wokeUp(SleepPiece(sleep)), inSheet: true, now: at(630))
        XCTAssertEqual(calls, Calls(logged: 2, notes: 2, flushes: 1), "its sheet asks as it closes")
    }

    func testAContinuedSleepIsNotCountedAgain() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        let model = SleepLogModel()
        model.continueSleep(sleep.id, settings: settings, now: at(660), in: context)
        XCTAssertTrue(sleep.isActive)
        XCTAssertNotNil(model.titleFocusDelay, "the running sleep's title")

        sleep.endTime = at(670)
        logged(model, .wokeUp(SleepPiece(sleep)), inSheet: false, now: at(670))
        XCTAssertNotNil(model.question, "still asked about")
        model.question = nil
        model.questionClosed(review: review)
        XCTAssertEqual(calls, Calls())
    }

    func testAContinueThatIsNoLongerPossibleLeavesTheFocus() throws {
        let sleep = try log(.nap, from: at(570), to: at(650))
        let model = SleepLogModel()
        model.continueSleep(sleep.id, settings: settings, now: at(771), in: context)
        XCTAssertFalse(sleep.isActive)
        XCTAssertNil(model.titleFocusDelay)
    }

    /// Also on the Sleep screen, whose card has a title only for a running
    /// sleep.
    func testContinueTimerInTheQuestionMovesTheFocusToTheTitle() throws {
        try addDays(naps: 0)
        let sleep = try log(.nap, from: at(570), to: at(650))
        for continues in [false, true] {
            let model = SleepLogModel()
            logged(model, .wokeUp(SleepPiece(sleep)), inSheet: false, now: at(650))
            let asked = try XCTUnwrap(model.question)
            if continues { asked.continueTimer(now: at(651), in: context) }
            model.question = nil
            model.questionClosed(review: review)
            XCTAssertEqual(model.titleFocusDelay != nil, continues)
        }
    }
}
