import XCTest
import SwiftData
@testable import BabyBloom

/// The week's shifts and the bedtime advice: both edges of every threshold,
/// the parent's "no", the 7 days on the calendar, and every offered time
/// inside the schedule's limits.
final class SleepWeekShiftTests: XCTestCase {

    private let row6 = SleepUsualTable.row(month: 6)!

    private func schedule(wake: Int = 420, bedtime: Int = 1170, naps: Int? = nil, month: Int = 6) -> SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: wake, bedtimeMinutes: bedtime, napCountManual: naps, hintsOn: nil,
                              correctedAgeMonths: month)
    }

    private func week(bedtimes: [Int] = [], wakes: [Int] = [], fullNights: [Int] = []) -> SleepWeek {
        SleepWeek(bedtimes: bedtimes, wakes: wakes, fullNights: fullNights)
    }

    private func bedtime(_ bedtimes: [Int], schedule: SleepSchedule? = nil, row: SleepUsualRow? = nil,
                         declined: SleepWeekShift.BedtimeDecline? = nil) -> SleepWeekShift.BedtimeShift? {
        SleepWeekShift.bedtime(week: week(bedtimes: bedtimes), row: row ?? row6, schedule: schedule ?? self.schedule(),
                               declined: declined)
    }

    func testTheSchedulesOfTheseTestsFitTheirDay() {
        XCTAssertNil(SleepScheduleFit.check(row: row6, schedule: schedule()))
        XCTAssertNil(SleepScheduleFit.check(row: row6, schedule: schedule(wake: 450, bedtime: 1140)))
    }

    // MARK: Bedtime

    func testTheBedtimeGapAt19And20And21() {
        XCTAssertNil(bedtime([1189, 1189, 1189]))
        XCTAssertEqual(bedtime([1190, 1190, 1190]),
                       .init(direction: .later, gapMinutes: 20, bedtimeMinutes: 1190, scheduleBedtimeMinutes: 1170))
        XCTAssertEqual(bedtime([1191, 1191, 1191])?.bedtimeMinutes, 1190, "on the 5-minute grid")
        XCTAssertNil(bedtime([1151, 1151, 1151]))
        XCTAssertEqual(bedtime([1150, 1150, 1150]),
                       .init(direction: .earlier, gapMinutes: -20, bedtimeMinutes: 1150, scheduleBedtimeMinutes: 1170))
        XCTAssertEqual(bedtime([1149, 1149, 1149])?.bedtimeMinutes, 1150)
    }

    func testTheBedtimeNeedsThreeObservations() {
        for gap in [19, 20, 21, 60] {
            XCTAssertNil(bedtime([1170 + gap, 1170 + gap]), "2 observations, gap \(gap)")
        }
        XCTAssertNotNil(bedtime([1200, 1200, 1200]))
    }

    func testTheMedianOfAnEvenCountIsTheMeanOfTheMiddleTwo() {
        XCTAssertNil(bedtime([1189, 1189, 1190, 1190]), "19.5")
        XCTAssertEqual(bedtime([1189, 1190, 1190, 1191])?.gapMinutes, 20)
        XCTAssertEqual(SleepWeekShift.median([5, 1, 3]), 3)
        XCTAssertNil(SleepWeekShift.median([]))
    }

    /// The median, not the mean: one late evening moves nothing.
    func testOneOddEveningDoesNotMoveTheMedian() {
        XCTAssertNil(bedtime([1170, 1175, 1165, 1400]))
    }

    func testABedtimeAfterMidnightCountsPastTheDay() {
        // 00:30 reads 1470: a schedule of 23:00 with three such nights is later, clamped to 23:30.
        let late = schedule(wake: 540, bedtime: 1380, month: 24)
        let shift = SleepWeekShift.bedtime(week: week(bedtimes: [1470, 1470, 1470]), row: nil, schedule: late,
                                           declined: nil)
        XCTAssertEqual(shift?.direction, .later)
        XCTAssertEqual(shift?.bedtimeMinutes, SleepScheduleLimits.latestBedtime)
    }

    func testNoOfferWhenTheLimitsLeaveTheScheduleWhereItIs() {
        let latest = schedule(wake: 540, bedtime: SleepScheduleLimits.latestBedtime, month: 24)
        XCTAssertNil(SleepWeekShift.bedtime(week: week(bedtimes: [1460, 1460, 1460]), row: nil, schedule: latest,
                                            declined: nil))
    }

    /// A tap never brings the notice that the day does not fit.
    func testNoOfferThatMakesTheDayMisfit() throws {
        // Any age with a fitting schedule and a bedtime in the limits that does not fit.
        let bedtimes = Array(stride(from: 1020, through: 1410, by: 5))
        let cases = (0...36).compactMap { month -> (SleepUsualRow, SleepSchedule, Int)? in
            guard let row = SleepUsualTable.row(month: month) else { return nil }
            let fitting = self.schedule(wake: 420, bedtime: row.defaultBedtime, month: month)
            guard SleepScheduleFit.check(row: row, schedule: fitting) == nil,
                  let misfit = bedtimes.first(where: {
                      abs($0 - fitting.bedtimeMinutes) >= 20
                          && SleepScheduleFit.check(row: row, wakeMinutes: 420, bedtimeMinutes: $0) != nil
                  }) else { return nil }
            return (row, fitting, misfit)
        }
        let (row, fitting, misfit) = try XCTUnwrap(cases.first)
        XCTAssertNil(bedtime([misfit, misfit, misfit], schedule: fitting, row: row))

        // The parent's own count: a bedtime that fits the age but not that count.
        let counted = (0...36).lazy.compactMap { month -> (SleepUsualRow, Int, Int)? in
            guard let row = SleepUsualTable.row(month: month) else { return nil }
            for count in row.naps where count > 0 {
                let set = self.schedule(wake: 420, bedtime: row.defaultBedtime, naps: count, month: month)
                guard SleepScheduleFit.check(row: row, schedule: set) == nil,
                      SleepBasePlan.make(row: row, schedule: set).napCountFits else { continue }
                if let off = bedtimes.first(where: {
                    abs($0 - set.bedtimeMinutes) >= 20
                        && SleepScheduleFit.check(row: row, wakeMinutes: 420, bedtimeMinutes: $0) == nil
                        && !SleepBasePlan.make(row: row, wakeMinutes: 420, bedtimeMinutes: $0, napCount: count).napCountFits
                }) { return (row, count, off) }
            }
            return nil
        }
        let (countRow, count, off) = try XCTUnwrap(counted.first)
        let month = countRow.month
        XCTAssertNil(bedtime([off, off, off], schedule: schedule(wake: 420, bedtime: countRow.defaultBedtime,
                                                                  naps: count, month: month), row: countRow))
        XCTAssertNotNil(bedtime([off, off, off], schedule: schedule(wake: 420, bedtime: countRow.defaultBedtime,
                                                                     month: month), row: countRow),
                        "Auto takes the other count")
    }

    // MARK: The "no"

    func testAfterANoTheShiftReturnsTenMinutesFurther() {
        let no = SleepWeekShift.BedtimeDecline(scheduleBedtimeMinutes: 1170, gapMinutes: 25)
        XCTAssertNil(bedtime([1195, 1195, 1195], declined: no))
        XCTAssertNil(bedtime([1204, 1204, 1204], declined: no), "stored + 9")
        XCTAssertEqual(bedtime([1205, 1205, 1205], declined: no)?.gapMinutes, 35, "stored + 10")
    }

    func testTheNoHoldsOnlyItsOwnDirectionAndItsOwnBedtime() {
        let no = SleepWeekShift.BedtimeDecline(scheduleBedtimeMinutes: 1170, gapMinutes: 25)
        XCTAssertEqual(bedtime([1150, 1150, 1150], declined: no)?.direction, .earlier, "the other way is new")
        let moved = schedule(bedtime: 1175)
        XCTAssertEqual(bedtime([1195, 1195, 1195], schedule: moved, declined: no)?.gapMinutes, 20,
                       "another bedtime makes the no void")
    }

    func testTheNoIsKeptOnThePhonePerBaby() throws {
        let (settings, done) = try settings()
        defer { done() }
        let baby = UUID(), other = UUID()
        XCTAssertNil(settings.bedtimeDecline(babyID: baby, scheduleBedtimeMinutes: 1170))
        let shift = SleepWeekShift.BedtimeShift(direction: .later, gapMinutes: 27.5, bedtimeMinutes: 1200,
                                                scheduleBedtimeMinutes: 1170)
        settings.declineBedtimeShift(shift, babyID: baby)
        XCTAssertEqual(settings.bedtimeDecline(babyID: baby, scheduleBedtimeMinutes: 1170),
                       .init(scheduleBedtimeMinutes: 1170, gapMinutes: 27.5))
        XCTAssertNil(settings.bedtimeDecline(babyID: other, scheduleBedtimeMinutes: 1170))
    }

    /// Read against another bedtime the no is gone, and going back to the
    /// old bedtime does not bring it back.
    func testAnotherBedtimeRemovesTheNo() throws {
        let (settings, done) = try settings()
        defer { done() }
        let baby = UUID()
        let shift = SleepWeekShift.BedtimeShift(direction: .later, gapMinutes: 25, bedtimeMinutes: 1195,
                                                scheduleBedtimeMinutes: 1170)
        settings.declineBedtimeShift(shift, babyID: baby)
        XCTAssertNil(settings.bedtimeDecline(babyID: baby, scheduleBedtimeMinutes: 1175))
        XCTAssertNil(settings.bedtimeDecline(babyID: baby, scheduleBedtimeMinutes: 1170))
    }

    // MARK: Wake

    private func wake(_ wakes: [Int], schedule: SleepSchedule? = nil) -> SleepWeekShift.WakeReading? {
        SleepWeekShift.wake(week: week(wakes: wakes), schedule: schedule ?? self.schedule())
    }

    func testTheWakeSpreadAt60And61() {
        XCTAssertNil(wake([390, 450, 420]))
        XCTAssertEqual(wake([389, 450, 420]), .spread(minutes: 61))
    }

    func testTheWakeShiftAt44And45KeepsTheDay() {
        XCTAssertNil(wake([464, 464, 464]))
        XCTAssertEqual(wake([465, 465, 465]), .shift(direction: .later, wakeMinutes: 465, bedtimeMinutes: 1215))
        XCTAssertNil(wake([376, 376, 376]))
        XCTAssertEqual(wake([375, 375, 375]), .shift(direction: .earlier, wakeMinutes: 375, bedtimeMinutes: 1125))
    }

    func testTheWakeNeedsThreeObservations() {
        XCTAssertNil(wake([465, 465]))
        XCTAssertNil(wake([300, 480]))
    }

    func testTheShiftWinsOverTheSpread() {
        XCTAssertEqual(wake([380, 465, 465, 465]), .shift(direction: .later, wakeMinutes: 465, bedtimeMinutes: 1215))
    }

    func testTheWakeShiftStopsAtTheLimits() {
        let late = schedule(wake: 540, bedtime: 1260)
        XCTAssertEqual(wake([600, 600, 600], schedule: late),
                       .shift(direction: .later, wakeMinutes: 570, bedtimeMinutes: 1290))
        let latest = schedule(wake: 570, bedtime: 1260)
        XCTAssertNil(wake([630, 630, 630], schedule: latest), "no room left: no offer, and no spread")
    }

    // MARK: Bedtime advice

    /// 07:30 to 19:00 at 6 months: a night of 12 h 30 min, 45 min over the usual range.
    private func advice(wake: Int = 450, bedtime: Int = 1140, naps: Int? = nil, fullNights: [Int]? = nil,
                        row: SleepUsualRow? = nil, lastShown: Date? = nil, today: Date = Date(),
                        calendar: Calendar = .current) -> SleepWeekShift.BedtimeAdvice? {
        let night = 1440 - (bedtime - wake)
        return SleepWeekShift.bedtimeAdvice(week: week(fullNights: fullNights ?? Array(repeating: night, count: 7)),
                                            row: row ?? row6, schedule: schedule(wake: wake, bedtime: bedtime, naps: naps),
                                            fit: nil, lastShown: lastShown, today: today, calendar: calendar)
    }

    func testTheAdviceWithAllFiveConditions() throws {
        let advice = try XCTUnwrap(advice())
        XCTAssertEqual(advice.direction, .later)
        XCTAssertEqual(advice.bedtimeMinutes, 450 + 1440 - row6.night.upperBound, "the night on the range's edge")
        XCTAssertTrue(advice.trial.napCountFits)
        XCTAssertEqual(advice.trial.bedtimeMinutes, advice.bedtimeMinutes)
    }

    func testTheAdviceForANightTooShort() throws {
        // 06:00 to 21:00: a night of 9 h, 75 min under.
        let advice = try XCTUnwrap(advice(wake: 360, bedtime: 1260))
        XCTAssertEqual(advice.direction, .earlier)
        XCTAssertEqual(advice.bedtimeMinutes, 360 + 1440 - row6.night.lowerBound)
    }

    /// Condition 1: the night outside the range by more than 20 minutes.
    func testTheNightOutsideBy20And21() {
        let edge = row6.night.upperBound
        XCTAssertNil(advice(bedtime: 450 + 1440 - (edge + 20)))
        XCTAssertNotNil(advice(bedtime: 450 + 1440 - (edge + 21)))
    }

    /// Condition 2: three full days.
    func testTwoFullDaysAreNotEnough() {
        XCTAssertNil(advice(fullNights: [750, 750]))
        XCTAssertNotNil(advice(fullNights: [750, 750, 750]))
    }

    /// Condition 3: the nights the baby slept past the same edge.
    func testTheRecordsConfirmTheDirection() {
        let edge = row6.night.upperBound
        XCTAssertNil(advice(fullNights: [edge, edge, edge]), "inside the range")
        XCTAssertNil(advice(fullNights: [600, 600, 600]), "the other side")
        XCTAssertNotNil(advice(fullNights: [edge + 1, edge + 1, edge + 1]))
    }

    /// Condition 4: the trial must be better by 20 min. Only the schedule's
    /// limits can stop the move short, so a row whose range lies past them
    /// shows it: the night can grow to 14 h and no further.
    func testTheTrialBetterBy20() {
        // "No naps" at a year: the trial has no window to break.
        let row = SleepUsualTable.row(month: 12)!.with(night: 860...900)
        func advice(night: Int) -> SleepWeekShift.BedtimeAdvice? {
            SleepWeekShift.bedtimeAdvice(week: week(fullNights: [800, 800, 800]), row: row,
                                         schedule: schedule(wake: 420, bedtime: 1440 - night + 420, naps: 0, month: 12),
                                         fit: nil, lastShown: nil, today: Date(), calendar: .current)
        }
        // A night of 13 h 50 min (30 under) gets to 14 h: 10 better.
        XCTAssertNil(advice(night: 830))
        // 13 h 20 min (60 under) to 14 h: 40 better.
        XCTAssertEqual(advice(night: 800)?.bedtimeMinutes, 420 + 1440 - SleepScheduleLimits.night.upperBound)
    }

    /// Condition 5: the parent's one nap cannot hold the later bedtime's day.
    func testATrialThatBreaksAWindowGivesNoAdvice() {
        XCTAssertNil(advice(naps: 1))
    }

    func testTheAdviceRestsSevenCalendarDaysAcrossATimeChange() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        func day(_ d: Int) -> Date { berlin.date(from: DateComponents(year: 2027, month: 3, day: d, hour: 9))! }
        // The clocks go forward on 28 March 2027.
        let shown = day(25)
        XCTAssertNotNil(advice(lastShown: shown, today: day(25), calendar: berlin), "the same date")
        XCTAssertNil(advice(lastShown: shown, today: day(26), calendar: berlin))
        XCTAssertNil(advice(lastShown: shown, today: day(31), calendar: berlin), "the 6th day")
        XCTAssertNotNil(advice(lastShown: shown, today: berlin.date(from: DateComponents(year: 2027, month: 4, day: 1,
                                                                                         hour: 0, minute: 5))!,
                               calendar: berlin), "the 7th day, five minutes in")
    }

    func testTheAdvicesDateIsKeptPerBabyFromItsFirstShow() throws {
        let (settings, done) = try settings()
        defer { done() }
        let baby = UUID()
        let calendar = Calendar.current
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 8))!
        settings.markBedtimeAdviceShown(on: morning, babyID: baby, calendar: calendar)
        settings.markBedtimeAdviceShown(on: morning.addingTimeInterval(6 * 3600), babyID: baby, calendar: calendar)
        XCTAssertEqual(settings.bedtimeAdviceShown(babyID: baby, calendar: calendar), calendar.startOfDay(for: morning))
        XCTAssertNil(settings.bedtimeAdviceShown(babyID: UUID()))
    }

    /// A wake left to the age's default moves with the bedtime: here the
    /// early bedtime pulled it to 06:00, and a later bedtime gives it back
    /// 07:00. The trial reads the day as the schedule will after the tap.
    func testTheAdviceReadsTheDefaultWakeAsItMoves() throws {
        let early = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: 960, napCountManual: nil, hintsOn: nil,
                                          correctedAgeMonths: 6)
        XCTAssertEqual(early.wakeMinutes, 360, "the default wake moved to fit 16:00")
        let advice = try XCTUnwrap(SleepWeekShift.bedtimeAdvice(week: week(fullNights: [840, 840, 840]), row: row6,
                                                                schedule: early, fit: nil, lastShown: nil,
                                                                today: Date(), calendar: .current))
        XCTAssertEqual(advice.trial.wakeMinutes, row6.defaultWake)
        XCTAssertEqual(advice.bedtimeMinutes, row6.defaultWake + 1440 - row6.night.upperBound, "the night on the edge")
    }

    func testTheWakeAfterATappedBedtime() {
        let set = schedule(wake: 450, bedtime: 1140)
        XCTAssertEqual(SleepWeekShift.wake(after: 1300, row: row6, schedule: set), 450, "a set wake stays")
        let free = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: 960, napCountManual: nil, hintsOn: nil,
                                         correctedAgeMonths: 6)
        XCTAssertEqual(SleepWeekShift.wake(after: 1200, row: row6, schedule: free), row6.defaultWake)
        XCTAssertEqual(SleepWeekShift.wake(after: 1000, row: row6, schedule: free), 400, "as far as 16:40 lets it")
        XCTAssertEqual(SleepWeekShift.wake(after: 1000, row: nil, schedule: free), 360, "past the table it stays")
    }

    func testTheAdviceDateMovesOnAfterSevenDays() throws {
        let (settings, done) = try settings()
        defer { done() }
        let baby = UUID()
        let calendar = Calendar.current
        let first = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!
        let week = calendar.date(byAdding: .day, value: 7, to: first)!
        settings.markBedtimeAdviceShown(on: first, babyID: baby, calendar: calendar)
        settings.markBedtimeAdviceShown(on: week, babyID: baby, calendar: calendar)
        XCTAssertEqual(settings.bedtimeAdviceShown(babyID: baby, calendar: calendar), calendar.startOfDay(for: week))
    }

    /// A date ahead of today (the clock was set back) holds nothing.
    func testAFutureDateDoesNotHoldTheAdvice() {
        let today = Date()
        let ahead = Calendar.current.date(byAdding: .day, value: 3, to: today)!
        XCTAssertTrue(SleepWeekShift.mayShowAdvice(lastShown: ahead, today: today, calendar: .current))
        XCTAssertNotNil(advice(lastShown: ahead, today: today))
    }

    /// The date is kept as a date: read in another time zone it is the same one.
    func testTheAdviceDateKeepsItsDateAcrossTimeZones() throws {
        let (settings, done) = try settings()
        defer { done() }
        let baby = UUID()
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let shortlyAfterMidnight = berlin.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 0, minute: 30))!
        settings.markBedtimeAdviceShown(on: shortlyAfterMidnight, babyID: baby, calendar: berlin)
        let read = try XCTUnwrap(settings.bedtimeAdviceShown(babyID: baby, calendar: newYork))
        XCTAssertEqual(newYork.dateComponents([.year, .month, .day], from: read),
                       DateComponents(year: 2026, month: 12, day: 11))
    }

    func testNoAdvicePastTheTable() {
        XCTAssertNil(SleepWeekShift.bedtimeAdvice(week: week(fullNights: [750, 750, 750]), row: nil,
                                                  schedule: schedule(wake: 450, bedtime: 1140), fit: nil,
                                                  lastShown: nil, today: Date(), calendar: .current))
    }

    // MARK: The schedule's limits

    /// Every time offered, over a grid of schedules and weeks, stays inside
    /// the limits, and a wake shift keeps the day's length. The engine
    /// clamps each offer to the limits itself; the grid holds that clamp
    /// against a later change to it.
    func testEveryOfferedTimeStaysInsideTheLimits() {
        var offers = 0
        for month in [0, 3, 6, 12, 24] {
            let row = SleepUsualTable.row(month: month)!
            for wake in stride(from: SleepScheduleLimits.wake.lowerBound, through: SleepScheduleLimits.wake.upperBound,
                               by: 15) {
                guard let bedtimes = SleepScheduleLimits.bedtimes(wakeMinutes: wake) else { continue }
                for bedtime in stride(from: bedtimes.lowerBound, through: bedtimes.upperBound, by: 15) {
                    let schedule = self.schedule(wake: wake, bedtime: bedtime, month: month)
                    for offset in stride(from: -240, through: 240, by: 10) {
                        let observed = Array(repeating: bedtime + offset, count: 3)
                        if let shift = SleepWeekShift.bedtime(week: week(bedtimes: observed), row: row,
                                                              schedule: schedule, declined: nil) {
                            offers += 1
                            XCTAssertTrue(SleepScheduleLimits.contains(wakeMinutes: wake,
                                                                       bedtimeMinutes: shift.bedtimeMinutes),
                                          "bedtime \(wake) \(bedtime) \(offset)")
                        }
                        let wakes = Array(repeating: wake + offset, count: 3)
                        if case .shift(_, let newWake, let newBedtime)? = SleepWeekShift.wake(week: week(wakes: wakes),
                                                                                             schedule: schedule) {
                            offers += 1
                            XCTAssertTrue(SleepScheduleLimits.contains(wakeMinutes: newWake, bedtimeMinutes: newBedtime),
                                          "wake \(wake) \(bedtime) \(offset)")
                            XCTAssertEqual(newBedtime - newWake, bedtime - wake, "the day's length")
                        }
                    }
                    let night = 1440 - (bedtime - wake)
                    if let advice = SleepWeekShift.bedtimeAdvice(week: week(fullNights: [night, night, night]), row: row,
                                                                 schedule: schedule, fit: nil, lastShown: nil,
                                                                 today: Date(), calendar: .current) {
                        offers += 1
                        XCTAssertTrue(SleepScheduleLimits.contains(wakeMinutes: wake,
                                                                   bedtimeMinutes: advice.bedtimeMinutes),
                                      "advice \(wake) \(bedtime)")
                    }
                }
            }
        }
        XCTAssertGreaterThan(offers, 1000, "the grid offers something to check")
    }

    // MARK: The week from the records

    private var berlin: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    private func terms(_ calendar: Calendar, now: Date) -> SleepBabyTerms {
        SleepBabyTerms(birthDate: calendar.date(byAdding: .month, value: -6, to: now)!, gestationalWeeks: nil,
                       wakeMinutes: 420, bedtimeMinutes: 1170, napCountManual: nil)
    }

    /// A night from `start` on date `day` (past 1440 is after midnight) to
    /// `end` on the next date, both in clock minutes.
    private func night(_ day: Int, _ start: Int, _ end: Int, today: Date, calendar: Calendar) -> SleepPiece {
        func at(_ day: Int, _ minutes: Int) -> Date {
            let date = calendar.date(byAdding: .day, value: day + minutes / 1440, to: today)!
            return calendar.date(bySettingHour: minutes % 1440 / 60, minute: minutes % 60, second: 0, of: date)!
        }
        return SleepPiece(start: at(day, start), end: at(day + 1, end), type: .night)
    }

    /// A date with only its bedtime, or only its wake, gives that one.
    func testEachEventIsReadOnItsOwn() {
        let calendar = berlin
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12, minute: 35))!
        let today = calendar.startOfDay(for: now)
        let pieces = [night(-3, 1170, 420, today: today, calendar: calendar),
                      night(-1, 1470, 400, today: today, calendar: calendar)]
        let week = SleepWeek.read(pieces, baby: terms(calendar, now: now), now: now, calendar: calendar)
        XCTAssertEqual(week.bedtimes, [1170, 1470], "-3 and -1, the latter after midnight")
        XCTAssertEqual(week.wakes, [420], "-2 only: today's wake is not in the week")
        XCTAssertEqual(week.fullDays, 0)
    }

    private func piece(_ day: Int, _ start: Int, _ end: Int, _ type: SleepEntry.SleepType, today: Date,
                       calendar: Calendar) -> SleepPiece {
        let date = calendar.date(byAdding: .day, value: day, to: today)!
        return SleepPiece(start: SleepDays.clockTime(start, on: date, calendar: calendar),
                          end: SleepDays.clockTime(end, on: date, calendar: calendar), type: type)
    }

    /// A night still running gives yesterday's bedtime and no wake.
    func testARunningNightGivesABedtimeOnly() {
        let calendar = berlin
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 5))!
        let today = calendar.startOfDay(for: now)
        let start = SleepDays.clockTime(1180, on: calendar.date(byAdding: .day, value: -1, to: today)!,
                                        calendar: calendar)
        let week = SleepWeek.read([SleepPiece(start: start, end: nil, type: .night)], baby: terms(calendar, now: now),
                                  now: now, calendar: calendar)
        XCTAssertEqual(week.bedtimes, [1180])
        XCTAssertEqual(week.wakes, [])
    }

    /// Tonight's night belongs to tomorrow: it is not yesterday's bedtime.
    func testTonightsNightIsNotInTheWeek() {
        let calendar = berlin
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 20, minute: 30))!
        let start = SleepDays.clockTime(1170, on: calendar.startOfDay(for: now), calendar: calendar)
        let week = SleepWeek.read([SleepPiece(start: start, end: nil, type: .night)], baby: terms(calendar, now: now),
                                  now: now, calendar: calendar)
        XCTAssertEqual(week.bedtimes, [])
        XCTAssertEqual(week.wakes, [])
    }

    /// A full date's night counts its time asleep, the waking left out.
    func testAFullNightCountsTheTimeAsleep() {
        let calendar = berlin
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12, minute: 35))!
        let today = calendar.startOfDay(for: now)
        let pieces = [night(-3, 1170, 60, today: today, calendar: calendar),
                      night(-3, 1530, 420, today: today, calendar: calendar),
                      piece(-2, 570, 630, .nap, today: today, calendar: calendar),
                      piece(-2, 810, 870, .nap, today: today, calendar: calendar),
                      piece(-2, 1020, 1050, .nap, today: today, calendar: calendar),
                      night(-2, 1170, 420, today: today, calendar: calendar)]
        let week = SleepWeek.read(pieces, baby: terms(calendar, now: now), now: now, calendar: calendar)
        XCTAssertEqual(week.fullNights, [660], "19:30 to 07:00 less the half hour awake")
    }

    /// The clock's times on the night the clocks go forward.
    func testATimeChangeDayReadsTheClock() {
        let calendar = berlin
        let now = calendar.date(from: DateComponents(year: 2027, month: 3, day: 30, hour: 12))!
        let today = calendar.startOfDay(for: now)
        let pieces = [night(-3, 1170, 420, today: today, calendar: calendar),
                      night(-2, 1200, 430, today: today, calendar: calendar)]
        let week = SleepWeek.read(pieces, baby: terms(calendar, now: now), now: now, calendar: calendar)
        XCTAssertEqual(week.bedtimes, [1170, 1200])
        XCTAssertEqual(week.wakes, [420, 430], "28 March reads 07:00, an hour short in elapsed time")
    }
}

#if targetEnvironment(simulator)
/// The rhythm seeds, read by the engine as they are named.
@MainActor
final class SleepWeekShiftSeedTests: XCTestCase {

    private let calendar = Calendar.current
    private var stores: [SeededStore] = []

    override func tearDown() {
        stores.removeAll()
        super.tearDown()
    }

    private func read(_ scenario: SeedScenario, shift: Int? = nil) throws -> (SleepWeek, SeededStore) {
        let key = "BBShiftMinutes"
        let before = UserDefaults.standard.object(forKey: key)
        if let shift { UserDefaults.standard.set("\(shift)", forKey: key) }
        defer {
            if let before { UserDefaults.standard.set(before, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
        let store = try SeededStore(scenario, at: "2026-11-30T12:35:00")
        stores.append(store)
        return (SleepWeek.read(in: store.context, baby: store.baby, now: store.now, calendar: calendar), store)
    }

    private func schedule(_ store: SeededStore) -> (SleepSchedule, SleepUsualRow?) {
        let month = store.terms.month(on: store.now)
        return (store.baby.sleepSchedule(correctedAgeMonths: month), SleepUsualTable.row(month: month))
    }

    func testTheBedtimeShiftSeeds() throws {
        for (shift, holds) in [(19, false), (20, true), (30, true)] {
            let (week, store) = try read(.bedtimeShift, shift: shift)
            let (schedule, row) = self.schedule(store)
            XCTAssertEqual(week.bedtimes.count, 7)
            let reading = SleepWeekShift.bedtime(week: week, row: row, schedule: schedule, declined: nil)
            XCTAssertEqual(reading != nil, holds, "shift \(shift)")
            if holds { XCTAssertEqual(reading?.bedtimeMinutes, schedule.bedtimeMinutes + shift / 5 * 5) }
        }
        let (few, store) = try read(.bedtimeFewObs)
        XCTAssertEqual(few.bedtimes.count, 2)
        XCTAssertNil(SleepWeekShift.bedtime(week: few, row: schedule(store).1, schedule: schedule(store).0, declined: nil))
        let (calm, calmStore) = try read(.calmAndHint1)
        XCTAssertNotNil(SleepWeekShift.bedtime(week: calm, row: schedule(calmStore).1, schedule: schedule(calmStore).0,
                                               declined: nil))
    }

    func testTheWakeSeeds() throws {
        let (spread, spreadStore) = try read(.wakeSpread)
        XCTAssertEqual(SleepWeekShift.wake(week: spread, schedule: schedule(spreadStore).0), .spread(minutes: 105))
        for (shift, holds) in [(44, false), (45, true)] {
            let (week, store) = try read(.wakeShift, shift: shift)
            let schedule = self.schedule(store).0
            let reading = SleepWeekShift.wake(week: week, schedule: schedule)
            if holds {
                XCTAssertEqual(reading, .shift(direction: .later, wakeMinutes: schedule.wakeMinutes + 45,
                                               bedtimeMinutes: schedule.bedtimeMinutes + 45))
            } else {
                XCTAssertNil(reading, "shift 44")
            }
        }
    }

    func testTheBedtimeAdviceSeeds() throws {
        let (week, store) = try read(.bedtimeAdvice)
        XCTAssertEqual(week.fullNights, Array(repeating: 750, count: 7), "07:30 to 19:00, no waking")
        let (schedule, row) = self.schedule(store)
        let pieces = try store.entries().map(SleepPiece.init)
        let fit = SleepFit.read(SleepHistory.window(pieces, baby: store.terms, now: store.now, calendar: calendar))
        for fit in [nil, fit] {
            let advice = SleepWeekShift.bedtimeAdvice(week: week, row: row, schedule: schedule, fit: fit, lastShown: nil,
                                                      today: store.now, calendar: calendar)
            XCTAssertEqual(advice?.direction, .later, "fit \(fit != nil)")
        }
        let (breaks, breaksStore) = try read(.bedtimeAdviceBreaks)
        let (breaksSchedule, breaksRow) = self.schedule(breaksStore)
        XCTAssertNil(SleepWeekShift.bedtimeAdvice(week: breaks, row: breaksRow, schedule: breaksSchedule, fit: nil,
                                                  lastShown: nil, today: breaksStore.now, calendar: calendar))
    }
}
#endif

private extension SleepWeekShiftTests {
    /// A phone's settings of its own, removed after the test.
    func settings() throws -> (SleepPlanDeviceSettings, () -> Void) {
        let suite = "SleepWeekShiftTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (SleepPlanDeviceSettings(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }
}

private extension SleepUsualRow {
    func with(night: ClosedRange<Int>) -> SleepUsualRow {
        SleepUsualRow(month: month, shortestWindow: shortestWindow, usualWindow: usualWindow,
                      longestUsualWindow: longestUsualWindow, windowCap: windowCap, daySleep: daySleep,
                      usualDay: usualDay, night: night, usualNight: usualNight, defaultWake: defaultWake,
                      defaultBedtime: defaultBedtime, longestNap: longestNap, shortNap: shortNap, lateStart: lateStart,
                      saneNap: saneNap, saneNight: saneNight, dayReminder: dayReminder, nightReminder: nightReminder,
                      naps: naps, usualNaps: usualNaps, totalHours: totalHours, weakEvidence: weakEvidence,
                      interpolated: interpolated)
    }
}
