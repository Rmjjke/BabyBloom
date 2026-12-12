import XCTest
@testable import BabyBloom

/// How records read as sleep days: one night joined from its pieces and filed
/// on its morning, naps on their own date, a full day.
final class SleepDayTests: XCTestCase {

    /// Europe/Berlin: the clocks go back on 25 Oct 2026.
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func night(_ start: Date, _ end: Date?) -> SleepPiece { SleepPiece(start: start, end: end, type: .night) }
    private func nap(_ start: Date, _ end: Date?) -> SleepPiece { SleepPiece(start: start, end: end, type: .nap) }

    /// 4 months (shortest window 1:30, so a 45 min gap) with a 07:00 wake.
    private let fourMonths = SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 7 * 60)

    private func split(_ pieces: [SleepPiece], rule: SleepJoinRule? = nil, now: Date? = nil)
        -> (nights: [SleepNight], naps: [SleepPiece]) {
        SleepDays.split(pieces, rule: rule ?? fourMonths, now: now ?? at(3, 12), calendar: calendar)
    }

    // MARK: One night

    func testThreePiecesAreOneNightOnTheMorningsDateWithTwoWakings() {
        let pieces = [night(at(1, 21), at(2, 1)), night(at(2, 1, 20), at(2, 4)), night(at(2, 4, 30), at(2, 6, 40))]
        let result = split(pieces.reversed())
        XCTAssertEqual(result.nights.count, 1)
        let n = try! XCTUnwrap(result.nights.first)
        XCTAssertEqual(n.date, at(2, 0), "filed on the morning's date")
        XCTAssertEqual(n.wakings, 2)
        XCTAssertEqual(n.start, at(1, 21))
        XCTAssertEqual(n.end, at(2, 6, 40))
        XCTAssertEqual(n.asleep, TimeInterval(530 * 60), "4 h + 2 h 40 + 2 h 10")
        XCTAssertEqual(n.awake, 50 * 60)
        XCTAssertTrue(result.naps.isEmpty)
    }

    func testAWakingBeforeTheMorningEdgeOfAnyLengthStaysInsideTheNight() {
        // Awake from 02:00 to 05:50: far longer than any join gap.
        let long = split([night(at(1, 20), at(2, 2)), night(at(2, 5, 50), at(2, 6, 30))])
        XCTAssertEqual(long.nights.count, 1)
        XCTAssertEqual(long.nights.first?.wakings, 1)
        // A waking at 03:00, back asleep at 03:05.
        let short = split([night(at(1, 20), at(2, 3)), night(at(2, 3, 5), at(2, 6))])
        XCTAssertEqual(short.nights.count, 1)
    }

    func testTheMorningEdgeIsTheEarlierOfSixAndTheScheduledWake() {
        // Wake 05:30: a piece at 05:45 is after the edge, and a 3 h gap is too long.
        let early = SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 5 * 60 + 30)
        let result = split([night(at(1, 20), at(2, 2, 45)), night(at(2, 5, 45), at(2, 6, 30))], rule: early)
        XCTAssertEqual(result.nights.count, 1)
        XCTAssertEqual(result.nights.first?.pieces.count, 1)
        XCTAssertEqual(result.naps.count, 1, "the late piece reads as a nap")
        // The same pieces with the 07:00 wake: 05:45 is before the 06:00 edge.
        XCTAssertEqual(split([night(at(1, 20), at(2, 2, 45)), night(at(2, 5, 45), at(2, 6, 30))]).nights.first?.pieces.count, 2)
    }

    // MARK: The morning top-up

    /// The schedule's wake at 07:15 lets a 07:05 start join: the latest join
    /// is the later of 07:00 and the wake.
    func testAMorningTopUpAfterAShortGapJoinsTheNight() {
        let rule = SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 7 * 60 + 15)
        let result = split([night(at(1, 21), at(2, 6, 40)), night(at(2, 7, 5), at(2, 7, 50))], rule: rule)
        XCTAssertEqual(result.nights.count, 1)
        XCTAssertEqual(result.nights.first?.wakings, 1)
        XCTAssertTrue(result.naps.isEmpty)
    }

    /// With the wake at 07:00 the latest join is 07:00, so 07:05 is too late
    /// and the piece reads as a nap even after a 25 min gap.
    func testATopUpAfterTheLatestJoinTimeStaysANap() {
        let result = split([night(at(1, 21), at(2, 6, 40)), night(at(2, 7, 5), at(2, 7, 50))])
        XCTAssertEqual(result.nights.first?.pieces.count, 1)
        XCTAssertEqual(result.naps.map(\.start), [at(2, 7, 5)])
        // A start at exactly 07:00 still joins.
        XCTAssertEqual(split([night(at(1, 21), at(2, 6, 40)), night(at(2, 7), at(2, 7, 50))]).nights.first?.pieces.count, 2)
    }

    func testAPieceStartingAt0940StaysANap() {
        let rule = SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 9 * 60 + 45)
        // 09:40 is past 09:30, the latest join whatever the wake.
        let result = split([night(at(1, 21), at(2, 9, 20)), night(at(2, 9, 40), at(2, 10, 30))], rule: rule)
        XCTAssertEqual(result.nights.first?.pieces.count, 1)
        XCTAssertEqual(result.naps.count, 1)
    }

    func testAStartAt0720JoinsWithTheScheduledWakeAt0730() {
        let rule = SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 7 * 60 + 30)
        let result = split([night(at(1, 21), at(2, 6, 40)), night(at(2, 7, 20), at(2, 8))], rule: rule)
        XCTAssertEqual(result.nights.first?.pieces.count, 2)
    }

    func testAGapOfHalfTheShortestWindowOrMoreDoesNotJoin() {
        // 45 min exactly: the gap has to be under it.
        let result = split([night(at(1, 21), at(2, 6, 10)), night(at(2, 6, 55), at(2, 7, 30))])
        XCTAssertEqual(result.nights.first?.pieces.count, 1)
        XCTAssertEqual(result.naps.count, 1)
    }

    func testANapTypedPieceNeverJoins() {
        let result = split([night(at(1, 21), at(2, 6, 40)), nap(at(2, 6, 50), at(2, 7, 30))])
        XCTAssertEqual(result.nights.first?.pieces.count, 1)
        XCTAssertEqual(result.naps.map(\.type), [.nap])
        // Not even inside the night, before the edge.
        let inside = split([night(at(1, 21), at(2, 1)), nap(at(2, 3), at(2, 4))])
        XCTAssertEqual(inside.nights.first?.pieces.count, 1)
        XCTAssertEqual(inside.naps.count, 1)
    }

    /// A nap typed between two night pieces ends the first; the second opens
    /// another night of the same morning, and the longer one is the night.
    func testANapTypedInsideTheNightSplitsIt() {
        let pieces = [night(at(1, 21), at(2, 1)), nap(at(2, 1, 20), at(2, 4)), night(at(2, 4, 30), at(2, 6, 40))]
        let days = SleepDays.make(pieces, from: at(2, 0), through: at(2, 0), rule: fourMonths,
                                  expectedNaps: 3, now: at(3, 12), calendar: calendar)
        XCTAssertEqual(days.first?.nights.count, 2)
        XCTAssertEqual(days.first?.night?.start, at(1, 21))
        XCTAssertEqual(days.first?.naps.count, 1)
    }

    /// After the edge a nap-typed piece still ends the night, and the night
    /// piece after it is a morning top-up, not a second night.
    func testANightPieceAfterAMorningNapIsANap() {
        let result = split([night(at(1, 21), at(2, 6)), nap(at(2, 6, 5), at(2, 6, 20)), night(at(2, 6, 25), at(2, 7))])
        XCTAssertEqual(result.nights.count, 1)
        XCTAssertEqual(result.naps.map(\.type), [.nap, .night])
    }

    func testARecordWithNoLengthIsNoWakingAndNoNap() {
        let result = split([night(at(1, 21), at(2, 2)), night(at(2, 2, 30), at(2, 2, 30)),
                            night(at(2, 2, 40), at(2, 2, 35)), night(at(2, 3), at(2, 6))])
        XCTAssertEqual(result.nights.first?.wakings, 1)
        XCTAssertEqual(result.nights.first?.asleep, TimeInterval(8 * 3600))
        // A nap saved with its end before its start does not make the day full.
        var pieces = usualDay(naps: 1)
        pieces.append(nap(at(2, 13), at(2, 12)))
        XCTAssertEqual(carryOverReads(pieces), false)
    }

    // MARK: Dates

    func testTheNightIsNotSplitAcrossMidnight() {
        let days = SleepDays.make([night(at(1, 22), at(2, 2))], from: at(1, 0), through: at(2, 0),
                                  rule: fourMonths, expectedNaps: 0, now: at(3, 12), calendar: calendar)
        XCTAssertEqual(days.map(\.nights.count), [0, 1])
        XCTAssertEqual(days.last?.night?.asleep, 4 * 3600)
    }

    func testANightBegunAfterMidnightBelongsToThatMorning() {
        let result = split([night(at(2, 0, 30), at(2, 6, 30))])
        XCTAssertEqual(result.nights.first?.date, at(2, 0))
    }

    func testNapsAreFiledOnTheirOwnDate() {
        let days = SleepDays.make([nap(at(2, 9, 30), at(2, 10, 45)), nap(at(2, 23, 30), at(3, 0, 30))],
                                  from: at(2, 0), through: at(3, 0), rule: fourMonths, expectedNaps: 0,
                                  now: at(3, 12), calendar: calendar)
        XCTAssertEqual(days.map(\.naps.count), [2, 0])
        XCTAssertEqual(days.first?.napAsleep(now: at(3, 12)), (75 + 60) * 60)
    }

    /// 06:00 on the day the clocks go back is still the clock's 06:00.
    func testTheMorningEdgeFollowsTheClockOnTheDayTheClocksChange() {
        let pieces = [night(at(24, 21, month: 10), at(25, 4, month: 10)), night(at(25, 5, 50, month: 10), at(25, 6, 30, month: 10))]
        let result = split(pieces, now: at(26, 12, month: 10))
        XCTAssertEqual(result.nights.count, 1)
        XCTAssertEqual(result.nights.first?.date, at(25, 0, month: 10))
        XCTAssertEqual(result.nights.first?.asleep, TimeInterval(520 * 60), "21:00 to 04:00 is 8 h across the repeated hour")
    }

    // MARK: A running night

    func testARunningNightCountsUpToNow() {
        let result = split([night(at(1, 21), at(2, 1)), night(at(2, 1, 30), nil)], now: at(2, 3))
        let n = try! XCTUnwrap(result.nights.first)
        XCTAssertTrue(n.isRunning)
        XCTAssertEqual(n.end, at(2, 3))
        XCTAssertEqual(n.asleep, TimeInterval(330 * 60))
        XCTAssertEqual(n.date, at(2, 0))
    }

    // MARK: A day the carry-over reads

    private func usualDay(naps: Int, nightAfter: Bool = true, morningRunning: Bool = false) -> [SleepPiece] {
        var pieces = [night(at(1, 19, 30), morningRunning ? nil : at(2, 7))]
        let slots = [(9, 30), (13, 0), (16, 45)]
        for (hour, minute) in slots.prefix(naps) {
            pieces.append(nap(at(2, hour, minute), at(2, hour + 1, minute)))
        }
        if nightAfter { pieces.append(night(at(2, 19, 30), at(3, 6, 50))) }
        return pieces
    }

    private func carryOverReads(_ pieces: [SleepPiece], expectedNaps: Int = 3, now: Date? = nil) -> Bool? {
        SleepDays.make(pieces, from: at(2, 0), through: at(2, 0), rule: fourMonths,
                       expectedNaps: expectedNaps, now: now ?? at(3, 12), calendar: calendar).first?.carryOverReads
    }

    func testADayTheCarryOverReadsHasAMorningWakeANightStartAndHalfTheExpectedNaps() {
        XCTAssertEqual(carryOverReads(usualDay(naps: 2)), true, "2 of 3 is at least half")
        XCTAssertEqual(carryOverReads(usualDay(naps: 1)), false, "1 of 3 is under half")
        XCTAssertEqual(carryOverReads(usualDay(naps: 1), expectedNaps: 2), true, "1 of 2 is half")
        XCTAssertEqual(carryOverReads(usualDay(naps: 3, nightAfter: false)), false, "no night start")
        XCTAssertEqual(carryOverReads(usualDay(naps: 3, morningRunning: true), now: at(2, 20)), false, "no morning wake")
    }

    // MARK: Records

    func testThePiecesComeBackUntouched() {
        let first = SleepEntry.manual(start: at(1, 21), end: at(2, 1), type: .night, location: nil)
        let second = SleepEntry.manual(start: at(2, 1, 20), end: at(2, 6, 40), type: .night, location: .crib)
        let entries = [first, second]
        let before = entries.map { ($0.id, $0.startTime, $0.endTime, $0.type) }
        let result = split(entries.map(SleepPiece.init))
        XCTAssertEqual(result.nights.first?.pieces.map(\.id), before.map(\.0))
        XCTAssertEqual(result.nights.first?.pieces.map(\.start), before.map(\.1))
        let after = entries.map { ($0.id, $0.startTime, $0.endTime, $0.type) }
        XCTAssertTrue(zip(before, after).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 && $0.2 == $1.2 && $0.3 == $1.3 })
    }

    // MARK: Thresholds

    func testTheJoinThresholdsAreParameters() {
        XCTAssertEqual(SleepJoinRule(minWakeWindow: 40 * 60, scheduleWakeMinutes: 420).joinGap, 25 * 60, "never under 25 min")
        XCTAssertEqual(SleepJoinRule(minWakeWindow: 285 * 60, scheduleWakeMinutes: 420).joinGap, 90 * 60, "never over 90 min")
        XCTAssertEqual(SleepJoinRule(minWakeWindow: 120 * 60, scheduleWakeMinutes: 420).joinGap, 60 * 60)
        XCTAssertEqual(SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 10 * 60).latestJoinMinutes, 9 * 60 + 30)
        XCTAssertEqual(SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 6 * 60 + 30).latestJoinMinutes, 7 * 60)
        // A 30 min gap: under 60 at a 2 h window, not under 25 at a newborn's.
        let pieces = [night(at(1, 21), at(2, 6, 20)), night(at(2, 6, 50), at(2, 7))]
        XCTAssertEqual(split(pieces, rule: SleepJoinRule(minWakeWindow: 120 * 60, scheduleWakeMinutes: 420)).nights.first?.pieces.count, 2)
        XCTAssertEqual(split(pieces, rule: SleepJoinRule(minWakeWindow: 40 * 60, scheduleWakeMinutes: 420)).nights.first?.pieces.count, 1)
    }

    func testTheWindowsReadTheTablesShortestColumn() {
        let windows = TableSleepWakeWindows()
        XCTAssertEqual(windows.shortestWakeWindow(correctedAgeMonths: 4), 90 * 60)
        XCTAssertEqual(windows.shortestWakeWindow(correctedAgeMonths: 0), 40 * 60)
        XCTAssertEqual(windows.shortestWakeWindow(correctedAgeMonths: 5), 100 * 60, "between 1:30 and 1:45, halves up to 5 min")
        XCTAssertEqual(windows.shortestWakeWindow(correctedAgeMonths: 37), 285 * 60, "the last row beyond 36")
        let schedule = SleepSchedule.resolve(wakeMinutes: 450, bedtimeMinutes: nil, napCountManual: nil,
                                             hintsOn: nil, correctedAgeMonths: 4)
        XCTAssertEqual(SleepJoinRule(schedule: schedule, correctedAgeMonths: 4),
                       SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 450))
    }

    // MARK: The PeriodSummary adapter

    /// A day's period reads pieces from 36 h before it: the night that began
    /// the evening before is the first day's, and the night that begins on
    /// the last evening belongs to the next period.
    func testAPeriodTakesTheNightThatStartedTheEveningBefore() {
        let start = at(2, 0), end = at(3, 0)
        let pieces = [night(at(1, 21), at(2, 1)), night(at(2, 1, 20), at(2, 6, 40)),
                      nap(at(2, 9, 30), at(2, 10, 30)), night(at(2, 19, 30), at(3, 6))]
        let fetched = pieces.filter { $0.start >= start.addingTimeInterval(-SleepDays.lookBack) }
        let input = PeriodSummary.Input(sleepPieces: fetched, start: start, end: end, rule: fourMonths,
                                        now: at(3, 12), calendar: calendar)
        let p = PeriodSummary.make(start: start, end: end, input: input, calendar: calendar)
        XCTAssertEqual(p.dayCount, 1)
        XCTAssertEqual(p.sleepByDay, [TimeInterval(620 * 60)], "4 h + 5 h 20 + the 1 h nap")
        XCTAssertEqual(p.longestSleep, (5 * 60 + 20) * 60, "the longest stretch, not the night's span")
    }

    func testTheAdapterKeepsAPeriodStartingMidDayOnItsCalendarDays() {
        let start = at(2, 14), end = at(4, 0)
        let input = PeriodSummary.Input(sleepPieces: [night(at(2, 20), at(3, 6))], start: start, end: end,
                                        rule: fourMonths, now: at(4, 12), calendar: calendar)
        let p = PeriodSummary.make(start: start, end: end, input: input, calendar: calendar)
        XCTAssertEqual(p.sleepByDay, [0, TimeInterval(10 * 3600)], "the night is 3 Dec's")
    }

    /// A period since 14:00 leaves out that morning's night and nap, and cuts
    /// a nap it began inside.
    func testAPeriodStartingMidDayLeavesOutTheSleepBeforeItsStart() {
        let start = at(2, 14), end = at(3, 0)
        let pieces = [night(at(1, 21), at(2, 6, 40)), nap(at(2, 9, 30), at(2, 10, 30)), nap(at(2, 13, 30), at(2, 15))]
        let input = PeriodSummary.Input(sleepPieces: pieces, start: start, end: end, rule: fourMonths,
                                        now: at(3, 12), calendar: calendar)
        let p = PeriodSummary.make(start: start, end: end, input: input, calendar: calendar)
        XCTAssertEqual(p.sleepByDay, [TimeInterval(3600)])
    }

    func testARunningSleepCanBeLeftOutOfAPeriod() {
        let start = at(2, 0), end = at(3, 0)
        let pieces = [night(at(1, 21), at(2, 1)), night(at(2, 1, 30), nil)]
        let counted = PeriodSummary.Input(sleepPieces: pieces, start: start, end: end, rule: fourMonths,
                                          now: at(2, 3), calendar: calendar)
        let finished = PeriodSummary.Input(sleepPieces: pieces, start: start, end: end, rule: fourMonths,
                                           includeRunning: false, now: at(2, 3), calendar: calendar)
        XCTAssertEqual(PeriodSummary.make(start: start, end: end, input: counted, calendar: calendar).sleepByDay,
                       [TimeInterval(330 * 60)])
        XCTAssertEqual(PeriodSummary.make(start: start, end: end, input: finished, calendar: calendar).sleepByDay,
                       [TimeInterval(4 * 3600)])
    }

    // MARK: An afternoon piece typed night

    func testAFinishedAfternoonPieceTypedNightReadsAsANapAndKeepsItsType() {
        let result = split([night(at(2, 13), at(2, 15))])
        XCTAssertTrue(result.nights.isEmpty)
        XCTAssertEqual(result.naps.count, 1)
        XCTAssertEqual(result.naps.first?.type, .night, "the record keeps its type")
    }

    func testTheAfternoonRuleRunsFromNoonToBeforeFive() {
        XCTAssertEqual(split([night(at(2, 12), at(2, 16, 59))]).naps.count, 1, "from 12:00, to 16:59")
        XCTAssertEqual(split([night(at(2, 13), at(2, 17))]).nights.count, 1, "ending at 17:00 is a night")
        // Begun before noon the afternoon rule leaves it be (a lone morning
        // piece may still read as a top-up nap by the morning rule).
        XCTAssertFalse(SleepDays.readsAsAfternoonNap(night(at(2, 11, 59), at(2, 14)), calendar: calendar),
                       "begun before noon")
        XCTAssertFalse(SleepDays.readsAsAfternoonNap(nap(at(2, 13), at(2, 15)), calendar: calendar))
    }

    func testARunningAfternoonPieceStaysANightPiece() {
        let result = split([night(at(2, 13), nil)], now: at(2, 14))
        XCTAssertEqual(result.nights.count, 1)
        XCTAssertTrue(result.naps.isEmpty)
    }

    func testAnAfternoonPieceNoLongerSwallowsTheEveningsBedtime() {
        let result = split([night(at(2, 13), at(2, 14, 30)), night(at(2, 19, 30), at(3, 6))], now: at(3, 12))
        XCTAssertEqual(result.naps.count, 1)
        XCTAssertEqual(result.nights.count, 1)
        XCTAssertEqual(result.nights.first?.start, at(2, 19, 30))
        XCTAssertEqual(result.nights.first?.date, at(3, 0))
    }

    // MARK: The last sleep

    func testTheLastSleepOfANightIsTheWholeNightAsleep() {
        let pieces = [night(at(1, 20), at(2, 1)), night(at(2, 1, 30), at(2, 6, 30))]
        XCTAssertEqual(SleepDays.lastSleep(pieces, rule: fourMonths, now: at(2, 7), calendar: calendar),
                       TimeInterval(600 * 60), "5 h + 5 h, the waking left out")
    }

    func testTheLastSleepOfANapIsItsOwnLength() {
        let pieces = [night(at(1, 20), at(2, 6)), nap(at(2, 9), at(2, 10, 15))]
        XCTAssertEqual(SleepDays.lastSleep(pieces, rule: fourMonths, now: at(2, 11), calendar: calendar),
                       TimeInterval(75 * 60))
        XCTAssertNil(SleepDays.lastSleep([], rule: fourMonths, now: at(2, 11), calendar: calendar))
    }
}
