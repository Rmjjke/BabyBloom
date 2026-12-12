import XCTest
@testable import BabyBloom

/// What the Home card says at a moment: its one state, the one notice under
/// it, and the questions a start or a stop raises. Days are built from
/// records on a fixed UTC calendar, so a minute here is a minute on the card.
final class SleepCardTests: XCTestCase {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    private var suite: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "SleepCardTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
    }

    private func nap(_ day: Int, _ start: Int, _ end: Int?) -> SleepPiece {
        SleepPiece(start: moment(day, start), end: end.map { moment(day, $0) }, type: .nap)
    }

    private func night(_ day: Int, _ start: Int, _ end: Int?) -> SleepPiece {
        SleepPiece(start: moment(day, start), end: end.map { moment(day, $0) }, type: .night)
    }

    /// Four usual days at 6 months (naps 09:30, 13:00, 16:45; nights 19:30
    /// to 07:00), the last night ending this morning.
    private func usualDays() -> [SleepPiece] {
        var pieces = [night(-5, 1170, 1860)]
        for day in -4 ... -1 {
            pieces += [nap(day, 570, 645), nap(day, 780, 870), nap(day, 1005, 1035), night(day, 1170, 1860)]
        }
        return pieces
    }

    private struct Day {
        let pieces: [SleepPiece]
        let row: SleepUsualRow?
        let schedule: SleepSchedule
        let rule: SleepJoinRule
        let expectedNaps: Int
    }

    private func day(_ pieces: [SleepPiece], month: Int = 6, wake: Int = 420, bedtime: Int = 1170,
                     napCount: Int? = nil, hintsOn: Bool = true) -> Day {
        let schedule = SleepSchedule(wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: napCount,
                                     hintsOn: hintsOn, wakeIsSet: true, bedtimeIsSet: true)
        let row = SleepUsualTable.row(month: month)
        return Day(pieces: pieces, row: row, schedule: schedule,
                   rule: SleepJoinRule(schedule: schedule, correctedAgeMonths: month),
                   expectedNaps: row.map { SleepBasePlan.make(row: $0, schedule: schedule).napCount } ?? 0)
    }

    /// `putDown`: a tap at that minute, made when the records were `before`
    /// (the same ones unless given).
    private func today(_ day: Day, at minute: Int, putDown: Int? = nil, before: Day? = nil) -> SleepToday {
        let tap = putDown.map { tapped in
            SleepPutDown(at: moment(0, tapped), lastSleepEnd: today(before ?? day, at: tapped).lastFinished?.end)
        }
        return SleepToday.read(pieces: day.pieces, rule: day.rule, expectedNaps: day.expectedNaps, putDown: tap,
                               now: moment(0, minute), calendar: Self.calendar)
    }

    private func read(_ day: Day, at minute: Int, putDown: Int? = nil, before: Day? = nil,
                      scheduleCheckDue: Bool = false,
                      newAge: SleepNewAge? = nil, lapseDue: Bool = false, dismissed: Set<SleepHint.Kind> = [],
                      memory: SleepCardMemory = SleepCardMemory()) -> SleepNow {
        SleepNow.read(today: today(day, at: minute, putDown: putDown, before: before),
                      row: day.row, schedule: day.schedule,
                      fit: nil, scheduleCheckDue: scheduleCheckDue, newAge: newAge, lapseDue: lapseDue,
                      dismissed: dismissed, memory: memory)
    }

    /// Every minute of the day, the memory carried from one to the next as
    /// the phone keeps it.
    private func walk(_ day: Day, _ body: (Int, SleepNow) -> Void) {
        var memory = SleepCardMemory()
        for minute in 0 ..< 1440 {
            let now = read(day, at: minute, memory: memory)
            memory = now.memory
            body(minute, now)
        }
    }

    private func hint(_ now: SleepNow) -> SleepHint? {
        if case .hint(let hint)? = now.notice { return hint }
        return nil
    }

    // MARK: States

    func testNothingLoggedReadsEmptyOnTheSchedulesPlan() {
        let now = read(day([]), at: 600)
        XCTAssertEqual(now.card.state, .empty)
        XCTAssertNil(now.card.line)
        XCTAssertEqual(now.plan.lastRealSleepEndMinutes, 420, "with no record the day starts at the schedule's wake")
    }

    /// Nothing logged: the card says how late the plan is only from 5 minutes
    /// past bedtime, so its label can name the time as the plan's.
    func testNothingLoggedPastBedtimeCarriesHowLate() {
        let empty = day([])
        let before = read(empty, at: 1170 + 4)
        XCTAssertEqual(before.card.state, .empty)
        XCTAssertNil(before.card.line, "under 5 minutes past is on time")
        let past = read(empty, at: 1170 + 5)
        XCTAssertEqual(past.card.state, .empty)
        XCTAssertEqual(past.card.line, .pastPlan(5))
        XCTAssertEqual(past.card.next, .night(bedtimeMinutes: 1170))
        XCTAssertEqual(read(empty, at: 1170 + 102).card.line, .pastPlan(100))
    }

    func testAWakingBeforeTheMorningEdgeReadsNightWakingNotUnlogged() {
        // The night ended at 02:40; at 03:00 nothing else is logged.
        var pieces = usualDays()
        pieces[pieces.count - 1] = night(-1, 1170, 1440 + 160)
        let now = read(day(pieces), at: 180)
        XCTAssertEqual(now.card.state, .nightWaking)
        XCTAssertNil(now.notice)
    }

    func testANightEndedBeforeTheSchedulesWakeReadsEarlyMorning() {
        var pieces = usualDays()
        pieces[pieces.count - 1] = night(-1, 1170, 1440 + 330)
        XCTAssertEqual(read(day(pieces), at: 345).card.state, .nightWaking, "before the morning edge")
        XCTAssertEqual(read(day(pieces), at: 390).card.state, .earlyMorning)
        XCTAssertNotEqual(read(day(pieces), at: 420).card.state, .earlyMorning)
    }

    func testTheRowsWeakEvidenceReachesTheCard() {
        XCTAssertTrue(read(day(usualDays(), month: 3), at: 480).card.weakEvidence)
        XCTAssertFalse(read(day(usualDays()), at: 480).card.weakEvidence)
    }

    func testTheFirstDayWithAPutDownReadsGettingAcquainted() {
        let first = day([nap(0, 570, 645)])
        let now = read(first, at: 700, putDown: 690)
        XCTAssertEqual(now.today.facts.history, .firstDay)
        XCTAssertEqual(now.card.state, .gettingAcquainted)
        XCTAssertFalse(now.plan.abandoned)
        XCTAssertEqual(read(first, at: 700).card.state, .gettingAcquainted)
    }

    // MARK: The accuracy notice

    /// One nap by 15:16 at 6 months: the day is past its cap with most naps
    /// missing, so the plan stops reading the record.
    private var abandonedDay: Day { day(usualDays() + [nap(0, 570, 645)]) }

    func testAnAbandonedDayAsksForTheMissingSleepsWhateverTheSwitch() {
        let on = read(abandonedDay, at: 916)
        XCTAssertTrue(on.plan.abandoned)
        XCTAssertEqual(on.notice, .addSleeps)
        XCTAssertEqual(on.memory.accuracySleepCount, 2, "the night and the nap")
        XCTAssertEqual(on.plan.lastRealSleepEndMinutes, 645, "the abandoned plan keeps the logged sleep's end")

        let off = read(day(usualDays() + [nap(0, 570, 645)], hintsOn: false), at: 916)
        XCTAssertEqual(off.notice, .addSleeps)
    }

    func testTheAccuracyNoticeClosesForTheDay() {
        var memory = read(abandonedDay, at: 916).memory
        memory.accuracyClosed = true
        XCTAssertNotEqual(read(abandonedDay, at: 1000, memory: memory).notice, .addSleeps)
    }

    /// The day stays abandoned after each added sleep, so only the added
    /// sleep can close the notice: a nap, then one the plan joins to the nap
    /// before it.
    func testAnAddedSleepClosesTheAccuracyNotice() {
        let cases = [(before: day(usualDays()), after: day(usualDays() + [nap(0, 540, 615)]), at: 930),
                     (before: abandonedDay, after: day(usualDays() + [nap(0, 570, 645), nap(0, 645, 660)]), at: 958)]
        for (before, after, minute) in cases {
            XCTAssertEqual(read(after, at: minute + 2).notice, .addSleeps, "due without the memory")
            XCTAssertEqual(read(after, at: minute + 2).today.facts.naps.count, 1)

            let shown = read(before, at: minute)
            XCTAssertEqual(shown.notice, .addSleeps)
            let closed = read(after, at: minute + 2, memory: shown.memory)
            XCTAssertTrue(closed.plan.abandoned)
            XCTAssertNotEqual(closed.notice, .addSleeps)

            // Due under another notice, not yet on screen.
            let covered = read(before, at: minute, scheduleCheckDue: true)
            XCTAssertEqual(covered.notice, .checkSchedule)
            XCTAssertNotEqual(read(after, at: minute + 2, memory: covered.memory).notice, .addSleeps)
        }
    }

    func testACancelledSleepLeavesTheAccuracyNotice() {
        let shown = read(abandonedDay, at: 930)
        let running = read(day(usualDays() + [nap(0, 570, 645), nap(0, 935, nil)]), at: 940, memory: shown.memory)
        XCTAssertEqual(running.card.state, .sleepRunning)
        XCTAssertEqual(read(abandonedDay, at: 945, memory: running.memory).notice, .addSleeps)
    }

    func testARunningNapOrAPutDownRulesTheAbandonedDayOut() {
        let running = read(day(usualDays() + [nap(0, 570, 645), nap(0, 910, nil)]), at: 916)
        XCTAssertFalse(running.plan.abandoned)
        XCTAssertEqual(running.card.state, .sleepRunning)
        XCTAssertFalse(read(abandonedDay, at: 916, putDown: 910).plan.abandoned)
    }

    func testAnAbandonedDayPastItsBedtimeSeemsNotLoggedAndHidesTheNotice() {
        let now = read(abandonedDay, at: 1170)
        XCTAssertTrue(now.plan.abandoned)
        XCTAssertTrue(now.plan.seemsNotLogged)
        XCTAssertEqual(now.card.state, .seemsNotLogged)
        XCTAssertNil(now.notice)
    }

    /// Before the morning edge the night is still going: a day the plan gave
    /// up on is not "left unlogged" yet.
    func testNoAccuracyNoticeBeforeTheMorningEdge() {
        var pieces = usualDays()
        pieces[pieces.count - 1] = night(-1, 1170, 1440 + 30)
        let now = read(day(pieces), at: 301)
        XCTAssertTrue(now.plan.abandoned)
        XCTAssertEqual(now.card.state, .nightWaking)
        XCTAssertNil(now.notice)
    }

    /// A night timer is filed on tomorrow, so today's plan reads abandoned
    /// under it; the card says a sleep runs and nothing else.
    func testNoAccuracyNoticeWhileANightRuns() {
        let now = read(day(usualDays() + [nap(0, 570, 645), night(0, 1170, nil)]), at: 1200)
        XCTAssertTrue(now.plan.abandoned)
        XCTAssertEqual(now.card.state, .sleepRunning)
        XCTAssertNil(now.notice)
    }

    // MARK: More states

    func testANightResumedAfterTheEdgeReadsToppingUp() {
        var pieces = usualDays()
        pieces[pieces.count - 1] = night(-1, 1170, 1440 + 370)
        let now = read(day(pieces + [night(0, 390, nil)]), at: 400)
        XCTAssertEqual(now.card.state, .toppingUp)
        XCTAssertNil(now.card.line)
    }

    func testNoNightAndNothingSinceTheEdgeReadsNightNotLogged() {
        let now = read(day(Array(usualDays().dropLast())), at: 600)
        XCTAssertEqual(now.card.state, .nightNotLogged)
        XCTAssertNil(now.notice)
    }

    func testANightLoggedAsANapReadsDayNotStarted() {
        var pieces = usualDays()
        pieces[pieces.count - 1] = nap(-1, 1170, 1860)
        XCTAssertEqual(read(day(pieces), at: 480).card.state, .dayNotStarted)
    }

    /// The same sleep, kept as a nap at the midnight question: the parent has
    /// said what it was, so the card follows the day instead of asking again.
    func testANightKeptAsANapIsNotReadAsADayNotStarted() {
        var pieces = usualDays()
        let kept = nap(-1, 1170, 1860)
        pieces[pieces.count - 1] = kept
        let shown = read(day(pieces), at: 480, memory: SleepCardMemory(keptAsNap: kept.id))
        XCTAssertNotEqual(shown.card.state, .dayNotStarted)
        XCTAssertEqual(shown.memory.keptAsNap, kept.id)
        let other = read(day(pieces), at: 480, memory: SleepCardMemory(keptAsNap: UUID()))
        XCTAssertEqual(other.card.state, .dayNotStarted, "another sleep kept as a nap says nothing of this one")
    }

    func testAnOverdueNapReadsTimeToSleepWithTheMinutesPast() {
        let missed = day(usualDays() + [nap(0, 570, 645)])
        XCTAssertEqual(read(missed, at: 760).card.state, .soon)
        XCTAssertEqual(read(missed, at: 780).card.state, .timeToSleep)
        XCTAssertEqual(read(missed, at: 780).card.line, .pastPlan(5))
        XCTAssertEqual(read(missed, at: 830).card.line, .pastPlan(55))
    }

    func testPutDownNowComesWithTheLineAndEachTapIsTheNewStart() {
        let missed = day(usualDays() + [nap(0, 570, 645)])
        // The next nap is planned at 12:53.
        XCTAssertFalse(read(missed, at: 777).card.offersPutDown, "4 minutes late")
        XCTAssertTrue(read(missed, at: 778).card.offersPutDown)

        for (tap, minute, line) in [(800, 800, nil), (800, 804, nil), (800, 805, 5), (815, 815, nil), (815, 821, 5),
                                    (815, 825, 10)] as [(Int, Int, Int?)] {
            let card = read(missed, at: minute, putDown: tap).card
            XCTAssertEqual(card.state, .timeToSleep, "\(minute)")
            XCTAssertEqual(card.next, .nap(startMinutes: tap, overdue: true), "\(minute)")
            XCTAssertEqual(card.line, line.map(SleepCard.Line.pastPlan), "\(minute)")
            XCTAssertEqual(card.offersPutDown, line != nil, "\(minute)")
        }
    }

    func testPutDownNowGoesWhenNoNapFitsAndTheLineStays() {
        // A nap still fits at 17:05 before the 19:30 bedtime.
        let evening = day(usualDays() + [nap(0, 570, 645), nap(0, 780, 870)])
        XCTAssertTrue(read(evening, at: 1020).card.offersPutDown)
        XCTAssertTrue(read(evening, at: 1025, putDown: 1020).card.offersPutDown)
        let tooLate = read(evening, at: 1026, putDown: 1020)
        XCTAssertEqual(tooLate.card.state, .timeToSleep)
        XCTAssertEqual(tooLate.card.line, .pastPlan(5))
        XCTAssertFalse(tooLate.card.offersPutDown)
    }

    func testAPassedBedtimeAndTheFirstDayOfferNoPutDown() throws {
        let done = read(day(usualDays() + [nap(0, 570, 645), nap(0, 780, 870), nap(0, 1005, 1035)]), at: 1200)
        XCTAssertEqual(done.card.state, .timeToSleep)
        XCTAssertNotNil(done.card.line)
        XCTAssertFalse(done.card.offersPutDown, "only bedtime is left")

        let window = try XCTUnwrap(SleepUsualTable.row(month: 6)).usualWindow
        let first = read(day([nap(0, 570, 645)]), at: 645 + window + 10)
        XCTAssertEqual(first.card.state, .gettingAcquainted)
        XCTAssertEqual(first.card.line, .pastPlan(10))
        XCTAssertFalse(first.card.offersPutDown)
    }

    func testTheSofterAgesOfferPutDownToo() {
        let young = day(usualDays(), month: 2, bedtime: 1305)
        let late = (420 ..< 700).map { read(young, at: $0).card }.first { $0.line == .pastPlan(5) }
        XCTAssertEqual(late?.state, .timeToSleep)
        XCTAssertEqual(late?.weakEvidence, true)
        XCTAssertEqual(late?.offersPutDown, true)
    }

    /// Without the tap this record is given up six minutes after it; while
    /// the tap counts it is not.
    func testATapThatStopsCountingLeavesTheDayAsWithoutIt() {
        XCTAssertFalse(read(abandonedDay, at: 1000, putDown: 910).plan.abandoned)
        let after = read(abandonedDay, at: 1100, putDown: 910)
        XCTAssertTrue(after.plan.abandoned)
        XCTAssertEqual(after.plan, read(abandonedDay, at: 1100).plan)
        XCTAssertEqual(after.card, read(abandonedDay, at: 1100).card)
    }

    /// The abandoned-day check reads the day as if its used tap were not there.
    func testATapWhoseNapIsLoggedCountsForNothingMore() {
        let used = read(abandonedDay, at: 916, putDown: 565, before: day(usualDays()))
        XCTAssertNil(used.today.facts.putDownMinutes)
        XCTAssertTrue(used.plan.abandoned)
        XCTAssertEqual(used.notice, .addSleeps)
    }

    func testASleepAddedBeforeATapDropsItAndTheParentCanTapAgain() throws {
        let missed = day(usualDays() + [nap(0, 570, 645)])
        XCTAssertEqual(read(missed, at: 821, putDown: 820).card.next, .nap(startMinutes: 820, overdue: true))
        let added = day(usualDays() + [nap(0, 570, 645), nap(0, 770, 810)])
        for minute in [821, 900, 1000] {
            let now = read(added, at: minute, putDown: 820, before: missed)
            XCTAssertNil(now.today.facts.putDownMinutes, "\(minute)")
            XCTAssertEqual(now.plan, read(added, at: minute).plan, "\(minute)")
        }
        let again = try XCTUnwrap((821...1025).first {
            read(added, at: $0, putDown: 820, before: missed).card.offersPutDown
        })
        XCTAssertEqual(read(added, at: again, putDown: again).card.next, .nap(startMinutes: again, overdue: true))
    }

    /// By the minute: another second in it is not another end.
    func testACorrectedEndDropsTheTap() {
        let missed = day(usualDays() + [nap(0, 570, 645)])
        func tap(end: Date) -> Int? {
            let now = day(usualDays() + [SleepPiece(start: moment(0, 570), end: end, type: .nap)])
            return read(now, at: 830, putDown: 820, before: missed).today.facts.putDownMinutes
        }
        XCTAssertEqual(tap(end: moment(0, 645)), 820)
        XCTAssertEqual(tap(end: moment(0, 645).addingTimeInterval(40)), 820)
        XCTAssertNil(tap(end: moment(0, 646)))
        XCTAssertNil(tap(end: moment(0, 644)))
        XCTAssertNil(read(day(usualDays()), at: 830, putDown: 820, before: missed).today.facts.putDownMinutes,
                     "the sleep was deleted")
    }

    /// Nothing clears a stored tap: with its nap deleted it counts again.
    func testDeletingTheTapsNapMakesItCountAgain() {
        let missed = day(usualDays() + [nap(0, 570, 645)])
        let logged = day(usualDays() + [nap(0, 570, 645), nap(0, 822, 860)])
        XCTAssertNil(read(logged, at: 861, putDown: 820, before: missed).today.facts.putDownMinutes)
        XCTAssertEqual(read(missed, at: 862, putDown: 820, before: missed).today.facts.putDownMinutes, 820)
    }

    /// The last logged sleep ended at 14:30, so at 2 months a sleep seems
    /// not logged from 19:30, also five minutes after a tap.
    func testSeemsNotLoggedComesBeforeATapThatStillCounts() {
        let nights = [night(-2, 1305, 1860), night(-1, 1305, 1860)]
        let young = day(nights + [nap(0, 510, 600), nap(0, 690, 780), nap(0, 820, 870)], month: 2, bedtime: 1305)
        XCTAssertTrue(read(young, at: 1165).card.offersPutDown)
        XCTAssertEqual(read(young, at: 1169, putDown: 1165).card.state, .timeToSleep)
        let covered = read(young, at: 1170, putDown: 1165)
        XCTAssertEqual(covered.card.state, .seemsNotLogged)
        XCTAssertFalse(covered.card.offersPutDown)
        XCTAssertEqual(covered.plan.nextSleep, .nap(startMinutes: 1165, overdue: true))
    }

    /// Each age on its default schedule, each nap of the day late: a sleep
    /// logged since the tap, for a time before it or after it, leaves the
    /// plan as with no tap, so the tap cannot move bedtime. Only the stored
    /// end drops the tap when that sleep ended by it.
    func testASleepLoggedSinceATapLeavesThePlanAsWithNoTap() throws {
        var compared = 0
        for month in [0, 2, 4, 6, 9, 12, 18, 36] {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            let (wake, bedtime) = (row.defaultWake, row.defaultBedtime)
            let nights = [night(-2, bedtime, 1440 + wake), night(-1, bedtime, 1440 + wake)]
            func record(_ naps: [SleepPiece]) -> Day { day(nights + naps, month: month, wake: wake, bedtime: bedtime) }
            let planned = read(record([]), at: wake).plan.base.naps
            for (count, next) in planned.enumerated() {
                let naps = planned.prefix(count).map { nap(0, $0.start, $0.end) }
                for tap in [next.start + 5, next.start + 35] where read(record(naps), at: tap).card.offersPutDown {
                    for added in [nap(0, tap - 25, tap - 5), nap(0, tap - 10, tap), nap(0, tap + 2, tap + 22)] {
                        for minute in [tap + 22, tap + 60, tap + 120] {
                            let after = read(record(naps + [added]), at: minute, putDown: tap, before: record(naps))
                            let what = "month \(month), \(count) naps, tap \(tap), at \(minute)"
                            XCTAssertEqual(after.plan, read(record(naps + [added]), at: minute).plan, what)
                            compared += 1
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(compared, 200)
    }

    func testTheLastFinishedRecordIsTheOneThatEndedLast() throws {
        XCTAssertNil(today(day([]), at: 600).lastFinished)
        XCTAssertNil(today(day([nap(0, 570, nil)]), at: 600).lastFinished)
        let nights = usualDays()
        XCTAssertEqual(today(day(nights), at: 480).lastFinished, nights.last)
        let pieces = nights + [nap(0, 570, 645), nap(0, 780, nil)]
        XCTAssertEqual(today(day(pieces), at: 800).lastFinished, pieces[pieces.count - 2])
    }

    // MARK: Figures

    func testARunningNapsBarAndEndComeFromItsPlan() throws {
        // A nap from 09:30; its plan ends 10:14.
        let running = day(usualDays() + [nap(0, 570, nil)])
        XCTAssertEqual(read(running, at: 570).figures.progress, 0)
        XCTAssertEqual(try XCTUnwrap(read(running, at: 592).figures.progress), 0.5, accuracy: 0.001)
        XCTAssertEqual(read(running, at: 592).figures.asleep, .plannedEnd(minutes: 614))
        XCTAssertEqual(read(running, at: 614).figures.asleep, .plannedEnd(minutes: 614))
        XCTAssertNil(read(running, at: 618).figures.asleep, "under 5 minutes over")
        XCTAssertEqual(read(running, at: 618).figures.progress, 1)
        XCTAssertEqual(read(running, at: 675).figures.asleep, .longerBy(minutes: 60))
    }

    func testASleepWithNoPlannedEndHasNoBarAndNoEnd() {
        func expectNothing(_ now: SleepNow, _ state: SleepCard.State, _ what: String) {
            XCTAssertEqual(now.card.state, state, what)
            XCTAssertNil(now.figures.progress, what)
            XCTAssertNil(now.figures.asleep, what)
        }
        expectNothing(read(day(usualDays() + [night(0, 1170, nil)]), at: 1200), .sleepRunning, "a night")
        expectNothing(read(day(usualDays() + [nap(0, 570, 645), nap(0, 780, 870), nap(0, 1005, 1035),
                                              nap(0, 1080, nil)]), at: 1090), .sleepRunning, "an unplanned nap")
        expectNothing(read(day(usualDays() + [nap(0, 600, nil)], napCount: 0), at: 620), .sleepRunning, "a night-only day")
        var resumed = usualDays()
        resumed[resumed.count - 1] = night(-1, 1170, 1440 + 370)
        expectNothing(read(day(resumed + [night(0, 390, nil)]), at: 400), .toppingUp, "a topped-up night")
    }

    func testTheNextSleepsBarRunsFromTheLastSleepToItsStart() throws {
        let missed = day(usualDays() + [nap(0, 570, 645)])
        // Awake from 10:45, the next nap at 12:53.
        XCTAssertEqual(read(missed, at: 645).figures.progress, 0)
        XCTAssertEqual(try XCTUnwrap(read(missed, at: 709).figures.progress), 0.5, accuracy: 0.001)
        XCTAssertEqual(read(missed, at: 776).figures.progress, 1)
        XCTAssertEqual(read(missed, at: 830).figures.progress, 1)
        XCTAssertNil(read(day([]), at: 600).figures.progress)
        XCTAssertNil(read(day([nap(0, 570, 645)]), at: 700).figures.progress, "the first day has no bar")
    }

    func testAWakeReadsJustWokeForItsFirstMinutes() {
        XCTAssertEqual(plannedDay(at: 647).card.state, .justWoke)
        XCTAssertEqual(plannedDay(at: 648).card.state, .justWoke)
        XCTAssertEqual(plannedDay(at: 649).card.state, .nextSleep)
    }

    // MARK: Notice order

    func testTheNoticesComeInTheirFixedOrder() throws {
        // The fit beats the ask to check the schedule: 2 years, 07:00 to 23:00.
        let long = day(usualDays(), month: 24, wake: 420, bedtime: 1380)
        guard case .scheduleMisfit(let misfit)? = read(long, at: 600, scheduleCheckDue: true).notice else {
            return XCTFail("the misfit comes first")
        }
        XCTAssertEqual(misfit.direction, .dayTooLong)

        XCTAssertEqual(read(abandonedDay, at: 916, scheduleCheckDue: true).notice, .checkSchedule)
        let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: 3, currentMonth: 6,
                                                  schedule: { _ in abandonedDay.schedule }))
        XCTAssertTrue(step.changed)
        XCTAssertEqual(read(abandonedDay, at: 916, newAge: step).notice, .newAge(step))
        XCTAssertEqual(read(abandonedDay, at: 916, scheduleCheckDue: true, newAge: step).notice, .checkSchedule)

        // The end of Premium: after a new age, before the record's accuracy.
        XCTAssertEqual(read(abandonedDay, at: 916, lapseDue: true).notice, .lapse)
        XCTAssertEqual(read(abandonedDay, at: 916, newAge: step, lapseDue: true).notice, .newAge(step))
        XCTAssertEqual(read(abandonedDay, at: 916, scheduleCheckDue: true, lapseDue: true).notice, .checkSchedule)
        // Still kept for the day under it.
        XCTAssertEqual(read(abandonedDay, at: 916, lapseDue: true).memory.accuracySleepCount, 2)
    }

    func testTheNoticesAboveTheHintIgnoreTheSwitch() throws {
        let off = day(usualDays() + [nap(0, 570, 645)], hintsOn: false)
        XCTAssertEqual(read(off, at: 916, scheduleCheckDue: true).notice, .checkSchedule)
        let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: 3, currentMonth: 6, schedule: { _ in off.schedule }))
        XCTAssertEqual(read(off, at: 916, newAge: step).notice, .newAge(step))
        XCTAssertEqual(read(off, at: 916, lapseDue: true).notice, .lapse)
        let long = day(usualDays(), month: 24, wake: 420, bedtime: 1380, hintsOn: false)
        guard case .scheduleMisfit? = read(long, at: 600).notice else { return XCTFail("the fit shows with hints off") }
    }

    // MARK: Hints

    func testAThresholdHintShowsPastShowAndGoesOnlyAtClear() {
        var shown = false
        var sides: [Bool] = []
        for over in [59, 61, 50, 46, 45, 44, 59, 61] {
            shown = SleepHint.latched(over, show: SleepHint.sleepingLongerShow, clear: SleepHint.sleepingLongerClear,
                                      wasShown: shown)
            sides.append(shown)
        }
        XCTAssertEqual(sides, [false, true, true, true, false, false, false, true])
        XCTAssertFalse(SleepHint.latched(nil, show: 60, clear: 45, wasShown: true))
    }

    func testANapPastItsPlanShowsSleepingLongerAnHourOver() {
        // A nap from 09:30 still running; its plan ends 10:14.
        let overlong = day(usualDays() + [nap(0, 570, nil)])
        XCTAssertNil(hint(read(overlong, at: 674)))
        XCTAssertEqual(hint(read(overlong, at: 675)), .sleepingLonger(overByMinutes: 61, napsLeft: true))
    }

    /// The hint names the sleep it adds on the 5-minute mark: 1 or 2 minutes
    /// would read "0".
    func testAShortNightHintsOnlyWhenTheAddedSleepRoundsAboveZero() throws {
        let today = today(day(usualDays()), at: 480)
        let others = Set(SleepHint.Kind.allCases).subtracting([.shortNight])
        var seen = Set<Int>()
        for month in [2, 6, 12] {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            // By the minute: at this shortfall no 5-minute bedtime gives an
            // addition of 1 or 2.
            for bedtime in 1080...1380 {
                let schedule = day([], bedtime: bedtime).schedule
                let plan = SleepDayPlan.make(
                    row: row, schedule: schedule,
                    fit: nil, facts: .init(wakeMinutes: 420, nightMinutes: row.night.lowerBound - 120), now: 480)
                guard !plan.base.isNightOnly else { continue }
                let added = plan.addedDaySleepMinutes
                seen.insert(added)
                var memory = SleepCardMemory()
                let hint = SleepHint.read(state: .nextSleep, today: today, plan: plan, row: row, schedule: schedule,
                                          fit: nil, dismissed: others, memory: &memory)
                XCTAssertEqual(hint, added > 2 ? .shortNight(addedMinutes: added) : nil, "\(month), \(bedtime)")
            }
        }
        XCTAssertTrue(seen.isSuperset(of: [0, 1, 2, 3]), "\(seen.sorted())")
    }

    func testAShortNapSaysEarlierAndLongerOnlyForTheNapRightAfterIt() {
        let others = Set(SleepHint.Kind.allCases).subtracting([.shortNap])
        func shortNapHint(_ naps: [SleepPiece], at minute: Int) -> SleepHint? {
            hint(read(day(usualDays() + naps), at: minute, dismissed: others))
        }
        XCTAssertEqual(shortNapHint([nap(0, 570, 590)], at: 600), .shortNap(nextEarlierAndLonger: true))
        XCTAssertEqual(shortNapHint([nap(0, 570, 590), nap(0, 690, 780)], at: 790),
                       .shortNap(nextEarlierAndLonger: false), "another nap has followed")
        XCTAssertNil(shortNapHint([nap(0, 570, 645)], at: 660))
    }

    func testTheThresholdSidesAreKeptPerDayOnThePhone() {
        let settings = SleepPlanDeviceSettings(defaults: suite)
        let day = moment(0, 600), nextDay = moment(1, 600)
        var memory = SleepCardMemory()
        memory.sleepingLonger = true
        settings.setCardMemory(memory, day: day, calendar: Self.calendar)
        XCTAssertEqual(settings.cardMemory(on: moment(0, 1200), calendar: Self.calendar), memory)
        XCTAssertEqual(settings.cardMemory(on: nextDay, calendar: Self.calendar), SleepCardMemory())

        settings.closeAccuracyNotice(day: day, calendar: Self.calendar)
        XCTAssertTrue(settings.cardMemory(on: day, calendar: Self.calendar).accuracyClosed)
        XCTAssertTrue(settings.cardMemory(on: day, calendar: Self.calendar).sleepingLonger)
    }

    func testAReadingForTheNextDayKeepsTodaysMemory() {
        let settings = SleepPlanDeviceSettings(defaults: suite)
        var today = SleepCardMemory(), tomorrow = SleepCardMemory()
        today.sleepingLonger = true
        tomorrow.bedtimeMoved = true
        settings.setCardMemory(today, day: moment(0, 600), calendar: Self.calendar)
        settings.setCardMemory(tomorrow, day: moment(1, 10), calendar: Self.calendar)
        XCTAssertEqual(settings.cardMemory(on: moment(0, 900), calendar: Self.calendar), today)
        XCTAssertEqual(settings.cardMemory(on: moment(1, 900), calendar: Self.calendar), tomorrow)

        settings.setCardMemory(SleepCardMemory(), day: moment(3, 600), calendar: Self.calendar)
        XCTAssertEqual(settings.cardMemory(on: moment(0, 900), calendar: Self.calendar), SleepCardMemory(),
                       "days far from the one written go")
    }

    func testReadNowStoresTheSideAndObeysADismissal() {
        let settings = SleepPlanDeviceSettings(defaults: suite)
        let overlong = day(usualDays() + [nap(0, 570, nil)])
        let id = UUID()
        func now(_ minute: Int) -> SleepNow {
            settings.readNow(today: today(overlong, at: minute), babyID: id, correctedMonth: 6,
                             schedule: { _ in overlong.schedule }, fit: nil, calendar: Self.calendar)
        }
        XCTAssertNotNil(hint(now(700)))
        XCTAssertTrue(settings.cardMemory(on: Self.today, calendar: Self.calendar).sleepingLonger)

        settings.dismissUntilTomorrow(SleepHint.Kind.sleepingLonger.rawValue, day: Self.today, calendar: Self.calendar)
        XCTAssertNil(hint(now(701)))
    }

    func testDismissingAKindHidesItsHintAndLetsTheNextShow() {
        let overlong = day(usualDays() + [nap(0, 570, nil)])
        XCTAssertNil(hint(read(overlong, at: 700, dismissed: [.sleepingLonger])))
        let carry = read(day(carryOverDays()), at: 420)
        guard case .carryOver? = hint(carry) else { return XCTFail("the carry-over is the first hint's second text") }
        XCTAssertNil(hint(read(day(carryOverDays()), at: 420, dismissed: [.earlyBedtime])))
    }

    /// Yesterday's naps were half an hour each, two of three.
    private func carryOverDays() -> [SleepPiece] {
        let yesterday = Self.calendar.date(byAdding: .day, value: -1, to: Self.today)!
        let start = Self.calendar.startOfDay(for: yesterday)
        let kept = usualDays().filter { !($0.type == .nap && Self.calendar.startOfDay(for: $0.start) == start) }
        return kept + [nap(-1, 570, 600), nap(-1, 780, 810), nap(0, 570, 645), nap(0, 780, 870), nap(0, 1005, 1035)]
    }

    // MARK: Night only

    /// "No naps" at 6 months: only the night is planned, so a nap moves
    /// nothing and no hint about the day can show.
    func testANightOnlyDayAtNapCountZeroIgnoresALoggedNap() {
        let bare = day(usualDays(), napCount: 0)
        let withNap = day(usualDays() + [nap(0, 600, 690)], napCount: 0)
        for minute in 420 ..< 1170 {
            let a = read(bare, at: minute), b = read(withNap, at: minute)
            XCTAssertEqual(a.card.state, .nightOnly, "\(minute)")
            XCTAssertEqual(b.card.state, (600 ..< 690).contains(minute) ? .sleepRunning : .nightOnly, "\(minute)")
            XCTAssertEqual(a.plan.bedtimeMinutes, b.plan.bedtimeMinutes, "\(minute)")
            if !(600 ..< 690).contains(minute) { XCTAssertEqual(a.plan.nextSleep, b.plan.nextSleep, "\(minute)") }
            XCTAssertNil(a.notice, "\(minute)")
            XCTAssertNil(b.notice, "\(minute)")
        }
    }

    func testNapCountZeroRunsNoFitCheck() {
        let auto = day(usualDays(), month: 24, wake: 420, bedtime: 1380)
        let none = day(usualDays(), month: 24, wake: 420, bedtime: 1380, napCount: 0)
        XCTAssertNotNil(SleepScheduleFit.check(row: auto.row, schedule: auto.schedule))
        XCTAssertNil(SleepScheduleFit.check(row: none.row, schedule: none.schedule))
        XCTAssertNil(read(none, at: 600).notice)
    }

    // MARK: Questions

    /// A usual morning: the first nap done, the plan's next nap ahead.
    private func plannedDay(at minute: Int) -> SleepNow {
        read(day(usualDays() + [nap(0, 570, 645), nap(0, 780, 870)].filter { $0.start <= moment(0, minute) }),
             at: minute)
    }

    func testANapFarPastItsPlanAsksWhetherItBeganEarlier() throws {
        let now = plannedDay(at: 700)
        let row = try XCTUnwrap(now.plan.base.naps.isEmpty ? nil : SleepUsualTable.row(month: 6))
        guard case .nap(let planned, false)? = now.plan.nextSleep else { return XCTFail("a nap is next") }
        let late = planned + row.lateStart
        XCTAssertEqual(SleepQuestions.atStart(startMinutes: late, plan: now.plan, row: row, viaEarlier: false), [])
        XCTAssertEqual(SleepQuestions.atStart(startMinutes: late + 1, plan: now.plan, row: row, viaEarlier: false),
                       [.fellAsleepEarlier(plannedStartMinutes: planned)])
        XCTAssertEqual(SleepQuestions.atStart(startMinutes: late + 1, plan: now.plan, row: row, viaEarlier: true), [])
    }

    /// At 6 months a nap counts from 40 min and runs at most 2 h 30 min.
    func testTheStopQuestions() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 6))
        func ask(_ minutes: Int, planned: Int? = nil, pastMidnight: Bool = false) -> [SleepQuestions.Question] {
            SleepQuestions.atStop(minutes: minutes, crossedMidnight: pastMidnight, plannedMinutes: planned, row: row)
        }
        XCTAssertEqual(ask(76, planned: 62), [], "14 min over plan")
        XCTAssertEqual(ask(77, planned: 62), [.confirmWake(.overPlan)], "15 min over plan")
        XCTAssertEqual(ask(150), [], "the longest nap")
        XCTAssertEqual(ask(151), [.confirmWake(.overLongest)], "past the longest nap")
        XCTAssertEqual(ask(151, planned: 137), [.confirmWake(.overLongest)], "14 min over plan, past the longest")
        XCTAssertEqual(ask(151, planned: 136), [.confirmWake(.overPlan)], "both: the plan's reason comes first")
        XCTAssertEqual(ask(56, planned: 93), [], "0.6 of the plan")
        XCTAssertEqual(ask(55, planned: 93), [.wokeEarly], "under 0.6 of the plan")
        XCTAssertEqual(ask(39), [.wokeEarly], "under a nap that counts")
        XCTAssertEqual(ask(40), [])
        XCTAssertEqual(ask(90, pastMidnight: true), [.logAsNight])
        XCTAssertEqual(ask(200, pastMidnight: true), [.confirmWake(.overLongest), .logAsNight], "two apply")
        XCTAssertEqual(ask(20, pastMidnight: true), [.wokeEarly, .logAsNight])
        XCTAssertEqual(SleepQuestions.atStop(minutes: 200, crossedMidnight: true, plannedMinutes: nil, row: nil),
                       [.logAsNight], "past the table only midnight is asked about")
        XCTAssertEqual(SleepQuestions.atStop(minutes: 300, crossedMidnight: false, plannedMinutes: nil, row: nil), [])
        XCTAssertEqual(SleepQuestions.atStop(minutes: 200, crossedMidnight: true, plannedMinutes: nil, row: row,
                                             nightOnly: true),
                       [.confirmWake(.overLongestNightOnly), .logAsNight], "a day with no nap in its plan")
    }

    func testNapOrNightIsAskedOnlyInTheEveningGap() {
        let now = plannedDay(at: 900)
        let plan = now.plan
        let lastEnd = plan.naps.map(\.end).max()!
        let bedtime = plan.scheduleBedtimeMinutes
        XCTAssertLessThan(lastEnd, bedtime - SleepQuestions.nightLeadMinutes)
        func kind(_ start: Int) -> SleepQuestions.Kind {
            SleepQuestions.kind(startMinutes: start, today: now.today, plan: plan)
        }
        XCTAssertEqual(kind(300), .night, "before the morning edge")
        XCTAssertEqual(kind(lastEnd - 1), .nap, "inside the last nap's slot")
        XCTAssertEqual(kind(lastEnd), .ask)
        XCTAssertEqual(kind(bedtime - 61), .ask)
        XCTAssertEqual(kind(bedtime - 60), .night)

        let nightOnly = read(day(usualDays(), napCount: 0), at: 900)
        for start in stride(from: 600, to: 1440, by: 5) {
            XCTAssertNotEqual(SleepQuestions.kind(startMinutes: start, today: nightOnly.today, plan: nightOnly.plan),
                              .ask, "a night-only day never asks (\(start))")
        }
    }

    /// The last nap no longer fits, so the plan's bedtime is earlier. The
    /// hour before the schedule's decides: a start before it is asked about.
    func testTheHourBeforeTheSchedulesBedtimeIsTheNight() {
        let now = read(day(usualDays() + [nap(0, 570, 645), nap(0, 780, 870)], bedtime: 1215), at: 1100)
        XCTAssertLessThan(now.plan.bedtimeMinutes, now.plan.scheduleBedtimeMinutes)
        let start = now.plan.scheduleBedtimeMinutes - 61
        XCTAssertGreaterThanOrEqual(start, now.plan.bedtimeMinutes - 60, "the plan's own hour has begun")
        XCTAssertEqual(SleepQuestions.kind(startMinutes: start, today: now.today, plan: now.plan), .ask)
        XCTAssertEqual(SleepQuestions.kind(startMinutes: start + 1, today: now.today, plan: now.plan), .night)
    }

    /// In the first months a planned nap can reach into the hour before
    /// bedtime. A start inside its slot is still that nap.
    func testANapSlotInTheHourBeforeBedtimeIsANap() throws {
        let naps = [nap(0, 480, 540), nap(0, 600, 690), nap(0, 780, 870), nap(0, 970, 1000)]
        let now = read(day(usualDays() + naps, month: 0, bedtime: 1260), at: 1204)
        let slot = try XCTUnwrap(now.plan.naps.last { $0.state == .planned || $0.state == .overdue })
        XCTAssertTrue((slot.start ..< slot.end).contains(1204), "\(slot)")
        XCTAssertEqual(SleepQuestions.kind(startMinutes: 1204, today: now.today, plan: now.plan), .nap)
        XCTAssertEqual(SleepQuestions.kind(startMinutes: slot.end, today: now.today, plan: now.plan), .night)
    }

    /// The last nap was planned for 40 minutes and ended after 5.
    func testALastNapThatEndedEarlyKeepsItsPlannedEndBeforeTheLastHour() throws {
        let naps = [nap(0, 570, 645), nap(0, 780, 870), nap(0, 1005, 1010)]
        let now = read(day(usualDays() + naps), at: 1012)
        let last = try XCTUnwrap(now.plan.naps.last { $0.start == 1005 })
        let planned = 1005 + (try XCTUnwrap(last.plannedMinutes))
        XCTAssertEqual(last.end, 1010)
        XCTAssertEqual(now.plan.naps.map(\.end).max(), 1010, "no nap is left after it")
        XCTAssertEqual(SleepQuestions.kind(startMinutes: planned - 1, today: now.today, plan: now.plan), .nap)
        XCTAssertEqual(SleepQuestions.kind(startMinutes: planned, today: now.today, plan: now.plan), .ask)
    }

    /// The night ended at 06:30, so a sleep at 06:50 would join it. After a
    /// nap in between, the rule that makes the nights reads it as a nap.
    func testASleepAfterANapDoesNotJoinTheNight() {
        let early: [SleepPiece] = usualDays().dropLast() + [night(-1, 1170, 1830)]
        let between = early + [nap(0, 395, 405)]
        XCTAssertLessThan(today(day(early), at: 410).edgeMinutes, 390)
        for (pieces, kind, running) in [
            (early, SleepQuestions.Kind.night, SleepToday.Running.night(startMinutes: 410, topUp: true)),
            (between, .nap, .nap(startMinutes: 410)),
        ] {
            let now = read(day(pieces), at: 410)
            XCTAssertEqual(SleepQuestions.kind(startMinutes: 410, today: now.today, plan: now.plan), kind)
            XCTAssertEqual(today(day(pieces + [night(0, 410, nil)]), at: 415).running, running)
        }
    }
}

#if targetEnvironment(simulator)
/// The seeded days the app is looked at with, read minute by minute.
extension SleepCardTests {

    private func seeded(_ scenario: SeedScenario, hintsOn: Bool = true) -> Day {
        let fixture = scenario.dayFixture
        let month = fixture.extraDays < 0 ? fixture.ageMonths - 1 : fixture.ageMonths
        let pieces = fixture.pieces.map { piece in
            SleepPiece(start: moment(piece.day, piece.start), end: piece.end.map { moment(piece.day, $0) },
                       type: piece.type)
        }
        let schedule = SleepSchedule.resolve(wakeMinutes: fixture.storedTimes?.wake,
                                             bedtimeMinutes: fixture.storedTimes?.bedtime,
                                             napCountManual: nil, hintsOn: nil, correctedAgeMonths: month)
        return day(pieces, month: month, wake: schedule.wakeMinutes, bedtime: schedule.bedtimeMinutes,
                   hintsOn: hintsOn)
    }

    private func start(of next: SleepDayPlan.NextSleep?) -> Int? {
        switch next {
        case .nap(let at, false)?: return at
        case .night(let bedtime)?: return bedtime
        default: return nil
        }
    }

    private static let planless: Set<SleepCard.State> = [
        .toppingUp, .sleepRunning, .empty, .nightWaking, .earlyMorning, .nightNotLogged, .dayNotStarted,
        .nightOnly, .seemsNotLogged,
    ]

    func testEverySeededMinuteReadsOneConsistentStateAndNotice() {
        for scenario in SeedScenario.dayPlanScenarios where scenario != .remindersFull {
            var lastSeen: [SleepHint.Kind: Int] = [:]
            var previous: SleepHint.Kind?
            walk(seeded(scenario)) { minute, now in
                let at = "\(scenario) \(minute)"
                let state = now.card.state
                if let hint = hint(now) {
                    XCTAssertTrue(SleepHint.allowed(in: state, running: now.today.running), at)
                    // A hint that went does not come back within ten minutes.
                    if hint.kind != previous, let seen = lastSeen[hint.kind] {
                        XCTAssertGreaterThan(minute - seen, 10, "\(at) \(hint.kind) flickers")
                    }
                    lastSeen[hint.kind] = minute
                }
                previous = hint(now)?.kind
                if now.notice == .addSleeps { XCTAssertFalse(SleepNow.addSleepsHiddenIn.contains(state), at) }

                switch state {
                case .empty:
                    // Only how late the plan is, from 5 minutes on.
                    if case .pastPlan(let over)? = now.card.line {
                        XCTAssertGreaterThanOrEqual(over, 5, at)
                    } else {
                        XCTAssertNil(now.card.line, at)
                    }
                case _ where Self.planless.contains(state):
                    XCTAssertNil(now.card.line, at)
                case .soon:
                    guard let start = start(of: now.card.next) else { return XCTFail(at) }
                    let left = start - minute
                    XCTAssertTrue((0 ... SleepCard.soonMostMinutes).contains(left), at)
                    switch now.card.line {
                    case .inMinutes?: XCTAssertGreaterThanOrEqual(left, 5, at)
                    case nil: XCTAssertLessThan(left, 5, at)
                    default: XCTFail(at)
                    }
                case .timeToSleep:
                    if case .pastPlan(let over)? = now.card.line { XCTAssertGreaterThanOrEqual(over, 5, at) }
                    else { XCTAssertNil(now.card.line, at) }
                case .nextSleep, .justWoke:
                    if case .pastPlan? = now.card.line { XCTFail(at) }
                default:
                    break
                }
            }
        }
    }

    func testTheHintsSwitchChangesOnlyTheHint() {
        for scenario in SeedScenario.dayPlanScenarios where scenario != .remindersFull {
            var on: [SleepNow] = []
            walk(seeded(scenario)) { _, now in on.append(now) }
            walk(seeded(scenario, hintsOn: false)) { minute, off in
                let at = "\(scenario) \(minute)"
                XCTAssertEqual(off.plan, on[minute].plan, at)
                XCTAssertEqual(off.card, on[minute].card, at)
                XCTAssertNil(hint(off), at)
                if hint(on[minute]) == nil { XCTAssertEqual(off.notice, on[minute].notice, at) }
                else { XCTAssertNil(off.notice, at) }
            }
        }
    }

    func testAWakingAtThreeReadsNightWaking() {
        XCTAssertEqual(read(seeded(.nightWaking0300), at: 180).card.state, .nightWaking)
    }

    /// The seed's first nap reads long, so the plan starts the second at
    /// 12:53, after a 128-minute window: "soon" starts 25 minutes before it
    /// (a fifth of the window), and "time to sleep" the minute after it.
    func testSoonOnTheUsualDay() {
        let usual = seeded(.dayOnPlan)
        let plan = read(usual, at: 747).plan
        XCTAssertEqual(plan.nextSleep, .nap(startMinutes: 773, overdue: false))
        XCTAssertTrue(plan.windows.contains(SleepBasePlan.Slot(start: 645, end: 773)))
        func card(_ minute: Int) -> SleepCard { read(usual, at: minute).card }
        XCTAssertEqual(card(747).state, .nextSleep)
        XCTAssertEqual(card(748).state, .soon)
        XCTAssertEqual(card(748).line, .inMinutes(25))
        XCTAssertEqual(card(765).line, .inMinutes(10))
        XCTAssertEqual(card(769).state, .soon)
        XCTAssertNil(card(769).line, "no number under 5 minutes")
        XCTAssertEqual(card(773).state, .soon)
        XCTAssertEqual(card(774).state, .timeToSleep)
        XCTAssertNil(card(777).line, "no amount past the plan under 5 minutes")
        XCTAssertEqual(card(778).line, .pastPlan(5))
    }

    func testAnEarlyBedtimeIsOfferedThenAppliedAndStays() {
        let short = seeded(.bedtimeEarly)
        guard case .earlyBedtime(let offered)? = hint(read(short, at: 916)) else { return XCTFail("offered") }
        XCTAssertFalse(offered.applied)
        XCTAssertEqual(offered.bedtimeMinutes, 1110)

        var memory = SleepCardMemory()
        for minute in 1026 ..< 1110 {
            let now = read(short, at: minute, memory: memory)
            memory = now.memory
            guard case .earlyBedtime(let early)? = hint(now) else { return XCTFail("\(minute)") }
            XCTAssertTrue(early.applied, "\(minute)")
            XCTAssertEqual(now.plan.bedtimeMinutes, 1110, "\(minute)")
            XCTAssertEqual(now.card.next, .night(bedtimeMinutes: 1110), "\(minute)")
        }
    }

    /// An overlong nap changes the day's nap count, and that hint shows first;
    /// once it is dismissed the next hint that holds takes its place.
    func testDismissingTheShownHintLetsTheNextShow() {
        let overlong = seeded(.napOverlong)
        var memory = SleepCardMemory()
        for minute in 0 ..< 776 { memory = read(overlong, at: minute, memory: memory).memory }
        XCTAssertEqual(hint(read(overlong, at: 776, memory: memory))?.kind, .napCountChanged)
        guard case .sleepingLonger? = hint(read(overlong, at: 776, dismissed: [.napCountChanged], memory: memory)) else {
            return XCTFail("the next hint shows")
        }
    }

    /// The usual day's first nap reads long, so by 16:30 the plan offers
    /// bedtime at 18:30 without moving the day's own.
    func testTheUsualDayOffersAnEarlyBedtimeAtHalfPastFour() {
        guard case .earlyBedtime(let early)? = hint(read(seeded(.dayOnPlan), at: 990)) else { return XCTFail("offered") }
        XCTAssertFalse(early.applied)
        XCTAssertEqual(early.bedtimeMinutes, 1110)
    }
}
#endif
