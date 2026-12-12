import XCTest
@testable import BabyBloom

final class SleepPlanTests: XCTestCase {

    // MARK: The table

    /// The Swift rows are the content file's rows: a number changed in one
    /// place and not the other fails here.
    func testTheTableMatchesTheContentFile() throws {
        let windows = try block("windows").map { c in
            SleepUsualTable.WindowsRow(month: Int(c[0])!, shortest: try minutes(c[1]), usual: try minutes(c[2]),
                                       longestUsual: try minutes(c[3]), cap: try minutes(c[4]), weak: c[5] == "weak")
        }
        XCTAssertEqual(windows, SleepUsualTable.windows)

        let dayNight = try block("day-night").map { c in
            SleepUsualTable.DayNightRow(month: Int(c[0])!, daySleep: try range(c[1], minutes), usualDay: try minutes(c[2]),
                                        night: try range(c[3], minutes), usualNight: try minutes(c[4]),
                                        defaultWake: try minutes(c[5]), defaultBedtime: try minutes(c[6]), weak: c[7] == "weak")
        }
        XCTAssertEqual(dayNight, SleepUsualTable.dayNight)

        let lengths = try block("lengths").map { c in
            SleepUsualTable.LengthsRow(month: Int(c[0])!, longestNap: try minutes(c[1]), shortNap: try minutes(c[2]),
                                       lateStart: try minutes(c[3]), saneNap: try minutes(c[4]), saneNight: try minutes(c[5]),
                                       dayReminder: try minutes(c[6]), nightReminder: try minutes(c[7]), weak: c[8] == "weak")
        }
        XCTAssertEqual(lengths, SleepUsualTable.lengths)

        let steps = try block("steps").map { c in
            SleepUsualTable.StepsRow(months: try range(c[0], whole), naps: try range(c[1], whole), usualNaps: Int(c[2])!,
                                     totalHours: try range(c[3], whole), weak: c[4] == "weak")
        }
        XCTAssertEqual(steps, SleepUsualTable.steps)
        XCTAssertEqual(SleepUsualTable.windows.map(\.month), SleepUsualTable.dayNight.map(\.month))
        XCTAssertEqual(SleepUsualTable.windows.map(\.month), SleepUsualTable.lengths.map(\.month))
    }

    /// The checks the content file asks of its own numbers.
    func testTheTablesOwnChecksHold() throws {
        for month in 0...36 {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            if !row.interpolated {
                let sum = row.usualNight + row.usualDay + row.usualWindow * (row.usualNaps + 1)
                XCTAssertLessThanOrEqual(abs(sum - 1440), 20, "month \(month): the usual day sums to \(sum) min")
            }
            XCTAssertLessThan(row.shortestWindow, row.usualWindow, "month \(month)")
            XCTAssertLessThan(row.usualWindow, row.longestUsualWindow, "month \(month)")
            XCTAssertLessThanOrEqual(row.longestUsualWindow, row.windowCap, "month \(month)")
            XCTAssertGreaterThan(row.dayReminder, row.longestNap, "month \(month)")
            XCTAssertLessThan(row.dayReminder, row.saneNap, "month \(month)")
            XCTAssertGreaterThan(row.nightReminder, row.night.upperBound, "month \(month)")
            XCTAssertLessThan(row.nightReminder, row.saneNight, "month \(month)")
            XCTAssertEqual(row.weakEvidence, month < 4, "month \(month)")
        }
    }

    func testAMonthBetweenAnchorsIsAStraightLineRoundedHalvesUp() throws {
        let five = try XCTUnwrap(SleepUsualTable.row(month: 5))
        XCTAssertTrue(five.interpolated)
        XCTAssertEqual(five.shortestWindow, 100, "1:30–1:45 → 97.5, halves up")
        XCTAssertEqual(five.usualWindow, 135)
        XCTAssertEqual(five.longestUsualWindow, 165)
        XCTAssertEqual(five.windowCap, 190, "2:45–3:30 → 187.5, halves up")
        XCTAssertEqual(five.defaultWake, 420)
        XCTAssertEqual(five.defaultBedtime, 1230, "20:45–20:15 → 20:30, on the quarter hour")
        XCTAssertEqual(five.usualNight, 630, "bedtime to wake")
        XCTAssertEqual(five.night, 585...690)
        XCTAssertEqual(five.shortNap, 40, "kept from the anchor before")
        XCTAssertEqual(five.saneNap, 240)
        XCTAssertEqual(five.dayReminder, five.longestNap + 30)
        XCTAssertEqual(five.nightReminder, 720, "the night's top + 30")
        XCTAssertEqual(five.naps, 3...4)
        XCTAssertEqual(five.usualNaps, 3)
        XCTAssertFalse(five.weakEvidence)

        let fifteen = try XCTUnwrap(SleepUsualTable.row(month: 15))
        XCTAssertEqual(fifteen.shortestWindow, 175, "2:45–3:00 → 172.5, halves up")
        XCTAssertEqual(fifteen.defaultBedtime, 1185)
        XCTAssertEqual(fifteen.usualNight, 675)
        XCTAssertEqual(fifteen.shortNap, 45)

        XCTAssertFalse(try XCTUnwrap(SleepUsualTable.row(month: 6)).interpolated)
        XCTAssertNil(SleepUsualTable.row(month: 37))
        XCTAssertEqual(SleepUsualTable.row(month: -1), SleepUsualTable.row(month: 0))
    }

    // MARK: The base plan

    /// Every month and every schedule inside the limits, 15 minutes apart:
    /// a schedule with no misfit gets a plan inside every hard limit with the
    /// windows growing toward the evening; a misfit's fix fits; a later
    /// bedtime never gives fewer naps.
    func testEveryScheduleInsideTheLimitsKeepsThePlansLines() throws {
        var failures: [String] = []
        var checked = 0, misfits = 0
        for month in 0...36 {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            for wake in stride(from: 300, through: 570, by: 15) {
                var naps = 0
                for bedtime in stride(from: wake + 15, through: SleepScheduleLimits.latestBedtime, by: 15)
                where SleepScheduleLimits.contains(wakeMinutes: wake, bedtimeMinutes: bedtime) {
                    checked += 1
                    let at = "month \(month) \(wake)→\(bedtime)"
                    let plan = SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: nil)
                    failures += layoutProblems(plan).map { "\(at): \($0)" }
                    if !row.naps.contains(plan.napCount) { failures.append("\(at): \(plan.napCount) naps outside the band") }
                    if plan.napCount < naps { failures.append("\(at): fewer naps than an earlier bedtime") }
                    naps = plan.napCount

                    if let misfit = SleepScheduleFit.check(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime) {
                        misfits += 1
                        if plan.napCountFits { failures.append("\(at): the plan fits but the schedule does not") }
                        if let fix = misfit.fixBedtimeMinutes {
                            if SleepScheduleFit.check(row: row, wakeMinutes: wake, bedtimeMinutes: fix) != nil {
                                failures.append("\(at): the fix \(fix) does not fit")
                            }
                            if (fix > bedtime) != (misfit.direction == .dayTooShort) {
                                failures.append("\(at): the fix moves the wrong way")
                            }
                        } else {
                            // The table's own rows always leave a fixing bedtime inside
                            // the limits; the no-fix answer is pinned with a made-up row.
                            failures.append("\(at): no fixing bedtime")
                        }
                        continue
                    }
                    if !plan.napCountFits { failures.append("\(at): fits but the count is flagged") }
                    let windows = plan.windows.map(\.minutes)
                    if windows.contains(where: { $0 < row.shortestWindow || $0 > row.windowCap }) {
                        failures.append("\(at): a window outside \(row.shortestWindow)–\(row.windowCap): \(windows)")
                    }
                    if zip(windows, windows.dropFirst()).contains(where: { $0 > $1 }) {
                        failures.append("\(at): the windows shrink: \(windows)")
                    }
                    if !row.daySleep.contains(plan.daySleepMinutes) {
                        failures.append("\(at): day sleep \(plan.daySleepMinutes) outside \(row.daySleep)")
                    }
                    if plan.naps.contains(where: { $0.minutes < row.shortNap || $0.minutes > row.longestNap }) {
                        failures.append("\(at): a nap outside \(row.shortNap)–\(row.longestNap): \(plan.naps.map(\.minutes))")
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 10_000)
        XCTAssertTrue(failures.isEmpty, "\(failures.count) problems, first: \(failures.prefix(5))")
        // The table leaves some schedules unfit at most ages; the check above saw them.
        XCTAssertGreaterThan(misfits, 0)
    }

    func testEveryMonthsDefaultScheduleFitsWithTheUsualNaps() throws {
        for month in 0...36 {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            let schedule = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: nil,
                                                 hintsOn: nil, correctedAgeMonths: month)
            XCTAssertEqual(schedule.wakeMinutes, row.defaultWake)
            XCTAssertEqual(schedule.bedtimeMinutes, row.defaultBedtime)
            XCTAssertNil(SleepScheduleFit.check(row: row, wakeMinutes: schedule.wakeMinutes,
                                                bedtimeMinutes: schedule.bedtimeMinutes), "month \(month)")
            let plan = SleepBasePlan.make(row: row, schedule: schedule)
            XCTAssertEqual(plan.napCount, row.usualNaps, "month \(month)")
            XCTAssertTrue(plan.napCountFits, "month \(month)")
        }
    }

    /// The source's worked example: at 6 months a bedtime half an hour later
    /// used to push a window past the age's limit. Here it does not.
    func testALaterBedtimeAtSixMonthsKeepsEveryWindowInside() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 6))
        for bedtime in [1200, 1230, 1260] {
            let plan = SleepBasePlan.make(row: row, wakeMinutes: 420, bedtimeMinutes: bedtime, napCount: nil)
            XCTAssertNil(SleepScheduleFit.check(row: row, wakeMinutes: 420, bedtimeMinutes: bedtime))
            XCTAssertEqual(plan.napCount, 3, "bedtime \(bedtime)")
            XCTAssertTrue(plan.windows.allSatisfy { (105...210).contains($0.minutes) }, "\(plan.windows.map(\.minutes))")
        }
    }

    func testThePlanReadsWakeWindowNapAndEndsAtBedtime() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 12))
        let plan = SleepBasePlan.make(row: row, wakeMinutes: 420, bedtimeMinutes: 1185, napCount: nil)
        XCTAssertEqual(plan.napCount, 2)
        XCTAssertTrue(layoutProblems(plan).isEmpty, "\(layoutProblems(plan))")
        // The nap nearest 13:00 is the main one and the longer.
        XCTAssertGreaterThan(plan.naps[1].minutes, plan.naps[0].minutes)
        XCTAssertGreaterThan(plan.windows[2].minutes, plan.windows[0].minutes, "the evening window is the longest")
    }

    // MARK: A schedule that cannot fit

    func testADayTooShortGetsALaterBedtime() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 24))
        let misfit = try XCTUnwrap(SleepScheduleFit.check(row: row, wakeMinutes: 570, bedtimeMinutes: 1170))
        XCTAssertEqual(misfit.neededDayMinutes, 615)
        XCTAssertEqual(misfit.scheduledDayMinutes, 600)
        XCTAssertEqual(misfit.differenceMinutes, 15)
        XCTAssertEqual(misfit.direction, .dayTooShort)
        XCTAssertEqual(misfit.fixBedtimeMinutes, 1185)
    }

    func testADayTooLongGetsAnEarlierBedtime() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 24))
        let misfit = try XCTUnwrap(SleepScheduleFit.check(row: row, wakeMinutes: 420, bedtimeMinutes: 1380))
        XCTAssertEqual(misfit.neededDayMinutes, 915)
        XCTAssertEqual(misfit.scheduledDayMinutes, 960)
        XCTAssertEqual(misfit.differenceMinutes, 45)
        XCTAssertEqual(misfit.direction, .dayTooLong)
        XCTAssertEqual(misfit.fixBedtimeMinutes, 1335)

        // The fix moves bedtime only: a wake before 05:00 still gets one.
        let early = try XCTUnwrap(SleepScheduleFit.check(row: row, wakeMinutes: 270, bedtimeMinutes: 1260))
        XCTAssertEqual(early.fixBedtimeMinutes, 1185)
    }

    /// No bedtime inside the limits fits: the numbers stay, the fix is none.
    /// The real table never gets here, so the row is made up.
    func testNoFixWhenNoBedtimeInsideTheLimitsFits() throws {
        let row = try made(from: XCTUnwrap(SleepUsualTable.row(month: 36)), shortest: 400, cap: 405)
        let misfit = try XCTUnwrap(SleepScheduleFit.check(row: row, wakeMinutes: 570, bedtimeMinutes: 1170))
        XCTAssertEqual(misfit.neededDayMinutes, 875)
        XCTAssertEqual(misfit.direction, .dayTooShort)
        XCTAssertNil(misfit.fixBedtimeMinutes, "09:30 + 14:35 is past 23:30")
    }

    // MARK: No naps

    func testNoNapsAndAnAgePastTheTableGiveTheSameNightOnlyPlan() throws {
        let twelve = try XCTUnwrap(SleepUsualTable.row(month: 12))
        let noNaps = SleepBasePlan.make(row: twelve, wakeMinutes: 420, bedtimeMinutes: 1200, napCount: 0)
        let past = SleepBasePlan.make(row: SleepUsualTable.row(month: 37), wakeMinutes: 420, bedtimeMinutes: 1200, napCount: nil)
        XCTAssertEqual(noNaps, past)
        XCTAssertTrue(noNaps.isNightOnly)
        XCTAssertEqual(noNaps.napCount, 0)
        XCTAssertTrue(noNaps.windows.isEmpty)
        XCTAssertEqual(noNaps.daySleepMinutes, 0)
        XCTAssertNil(SleepScheduleFit.check(row: nil, wakeMinutes: 420, bedtimeMinutes: 1200))
        XCTAssertTrue(twelve.allowsNoNaps)
        XCTAssertFalse(try XCTUnwrap(SleepUsualTable.row(month: 11)).allowsNoNaps)
        XCTAssertEqual(twelve.dailyTargetMinutes(napCount: 0), twelve.usualNight)
        XCTAssertEqual(twelve.dailyTargetMinutes(napCount: nil), twelve.usualNight + twelve.usualDay)
    }

    /// A parent's count is used as given; one that cannot fit says so.
    func testAParentsCountIsKeptAndFlaggedWhenItCannotFit() throws {
        let six = try XCTUnwrap(SleepUsualTable.row(month: 6))
        let one = SleepBasePlan.make(row: six, wakeMinutes: 420, bedtimeMinutes: 1215, napCount: 1)
        XCTAssertEqual(one.napCount, 1)
        XCTAssertFalse(one.napCountFits)
        XCTAssertTrue(layoutProblems(one).isEmpty, "\(layoutProblems(one))")
        let four = SleepBasePlan.make(row: six, wakeMinutes: 420, bedtimeMinutes: 1215, napCount: 4)
        XCTAssertEqual(four.napCount, 4)
        XCTAssertTrue(four.napCountFits)
    }

    // MARK: Readers and time

    @MainActor
    func testTheReadersTakeTheTable() {
        let defaults = TableSleepScheduleDefaults()
        XCTAssertEqual(defaults.schedule(correctedAgeMonths: 0), SleepScheduleDefault(wakeMinutes: 420, bedtimeMinutes: 1350))
        XCTAssertEqual(defaults.schedule(correctedAgeMonths: 36), SleepScheduleDefault(wakeMinutes: 435, bedtimeMinutes: 1200))
        XCTAssertEqual(defaults.schedule(correctedAgeMonths: 40), defaults.schedule(correctedAgeMonths: 36))
        XCTAssertEqual(TableSleepWakeWindows().shortestWakeWindow(correctedAgeMonths: 40), 285 * 60)
    }

    func testTheRowFollowsTheCorrectedAge() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-30T12:00:00Z"))
        let calendar = Calendar(identifier: .gregorian)
        let born = try XCTUnwrap(calendar.date(byAdding: .day, value: -130, to: now))
        XCTAssertEqual(SleepUsualTable.correctedAgeMonths(birthDate: born, gestationalWeeks: nil, now: now), 4)
        XCTAssertEqual(SleepUsualTable.correctedAgeMonths(birthDate: born, gestationalWeeks: 28, now: now), 1)
        XCTAssertEqual(SleepUsualTable.row(birthDate: born, gestationalWeeks: 28, now: now)?.month, 1)
        // Past two years the correction stops.
        let older = try XCTUnwrap(calendar.date(byAdding: .day, value: -800, to: now))
        XCTAssertEqual(SleepUsualTable.correctedAgeMonths(birthDate: older, gestationalWeeks: 28, now: now),
                       SleepUsualTable.correctedAgeMonths(birthDate: older, gestationalWeeks: nil, now: now))
    }

    /// Born at 20:00: the six-month row is the whole day's from midnight,
    /// so the morning's plan and the bedtime reminder made then stand on it.
    func testTheAgeStepsAtMidnightNotAtTheHourOfBirth() throws {
        let calendar = Calendar(identifier: .gregorian)
        func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day,
                                                             hour: hour, minute: minute)))
        }
        let born = try at(6, 11, 20)
        for (now, months) in [(try at(12, 10, 23, 59), 5), (try at(12, 11, 0), 6), (try at(12, 11, 7), 6),
                              (try at(12, 11, 19, 59), 6), (try at(12, 11, 21), 6)] {
            XCTAssertEqual(SleepUsualTable.correctedAgeMonths(birthDate: born, gestationalWeeks: nil, now: now),
                           months, "\(now)")
            XCTAssertEqual(SleepUsualTable.row(birthDate: born, gestationalWeeks: nil, now: now)?.month, months)
        }
        XCTAssertEqual(Baby.describeAge(from: born, to: try at(6, 12, 7)), PluralFamily.ageDays.text(1),
                       "a day old the next morning")
        // Born at 34 weeks, also at 20:00: corrected to June 11, the day still turns at midnight.
        XCTAssertEqual(SleepUsualTable.correctedAgeMonths(birthDate: try at(4, 30, 20), gestationalWeeks: 34,
                                                          now: try at(12, 11, 7)), 6)
    }

    /// The plan's clock times hold on the morning the clocks go forward.
    func testASlotKeepsItsClockTimeOnADaylightSavingDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12)))
        let interval = try XCTUnwrap(SleepBasePlan.Slot(start: 60, end: 420).interval(on: day, calendar: calendar))
        XCTAssertEqual(calendar.component(.hour, from: interval.start), 1)
        XCTAssertEqual(calendar.component(.hour, from: interval.end), 7)
        XCTAssertEqual(interval.duration, 5 * 3600, "one hour of the night does not exist")
    }

    // MARK: Helpers

    /// The slots run wake → window → nap → … → window → bedtime with no gap.
    private func layoutProblems(_ plan: SleepBasePlan) -> [String] {
        guard !plan.isNightOnly else { return plan.windows.isEmpty ? [] : ["windows on a night-only plan"] }
        var problems: [String] = []
        if plan.windows.count != plan.naps.count + 1 { problems.append("\(plan.windows.count) windows for \(plan.naps.count) naps") }
        var clock = plan.wakeMinutes
        for (i, window) in plan.windows.enumerated() {
            if window.start != clock || window.minutes <= 0 { problems.append("window \(i) at \(window)") }
            clock = window.end
            if i < plan.naps.count {
                if plan.naps[i].start != clock || plan.naps[i].minutes <= 0 { problems.append("nap \(i) at \(plan.naps[i])") }
                clock = plan.naps[i].end
            }
        }
        if clock != plan.bedtimeMinutes { problems.append("ends at \(clock), not at bedtime") }
        if plan.naps.map(\.minutes).reduce(0, +) != plan.daySleepMinutes { problems.append("naps do not sum to day sleep") }
        return problems
    }

    private func made(from row: SleepUsualRow, shortest: Int, cap: Int) -> SleepUsualRow {
        SleepUsualRow(month: row.month, shortestWindow: shortest, usualWindow: shortest + 2,
                      longestUsualWindow: shortest + 4, windowCap: cap,
                      daySleep: row.daySleep, usualDay: row.usualDay, night: row.night, usualNight: row.usualNight,
                      defaultWake: row.defaultWake, defaultBedtime: row.defaultBedtime,
                      longestNap: row.longestNap, shortNap: row.shortNap, lateStart: row.lateStart,
                      saneNap: row.saneNap, saneNight: row.saneNight,
                      dayReminder: row.dayReminder, nightReminder: row.nightReminder,
                      naps: row.naps, usualNaps: row.usualNaps, totalHours: row.totalHours,
                      weakEvidence: row.weakEvidence, interpolated: row.interpolated)
    }

    /// The cells of a table block of the content file, header and rule left out.
    private func block(_ name: String) throws -> [[String]] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appending(path: "teamdocs/content/sleep-usual-table.md"), encoding: .utf8)
        let start = try XCTUnwrap(text.range(of: "<!-- table:\(name) -->"), "no block \(name)")
        let end = try XCTUnwrap(text.range(of: "<!-- end -->", range: start.upperBound..<text.endIndex))
        let lines = text[start.upperBound..<end.lowerBound].split(separator: "\n").filter { $0.hasPrefix("|") }
        return lines.dropFirst(2).map { line in
            line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }

    private struct BadCell: Error { let text: String }

    private func minutes(_ text: String) throws -> Int {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { throw BadCell(text: text) }
        return parts[0] * 60 + parts[1]
    }

    private func whole(_ text: String) throws -> Int {
        guard let value = Int(text) else { throw BadCell(text: text) }
        return value
    }

    /// "a–b" or a single value.
    private func range(_ text: String, _ value: (String) throws -> Int) throws -> ClosedRange<Int> {
        let ends = try text.split(separator: "–").map { try value(String($0)) }
        guard let low = ends.first, let high = ends.last else { throw BadCell(text: text) }
        return low...high
    }
}
