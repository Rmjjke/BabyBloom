import XCTest
@testable import BabyBloom

/// "Baby's energy": the zones of a window by its length, the states that
/// show it, the plan it reads, over every seeded day at every minute.
final class BabyEnergyTests: XCTestCase {

    private let calendar = Calendar.current
    private let today = Calendar.current.startOfDay(for: AppClock.parse("2026-11-30T12:00:00")!)

    private func lengths(_ minutes: Int, beforeNight: Bool = false) -> [BabyEnergy.Zone: Int] {
        let segments = BabyEnergy.zones(window: .init(start: 600, end: 600 + minutes), beforeNight: beforeNight)
        return Dictionary(uniqueKeysWithValues: segments.map { ($0.zone, $0.minutes) })
    }

    // MARK: The zones

    /// 20 % and 30 % of the window, each held between its two lengths.
    func testTheZonesAreSharesHeldBetweenTheirLengths() {
        XCTAssertEqual(lengths(60), [.calm: 12, .play: 30, .windDown: 18])
        XCTAssertEqual(lengths(100), [.calm: 20, .play: 50, .windDown: 30])
        // Both at their least.
        XCTAssertEqual(lengths(45), [.calm: 10, .play: 20, .windDown: 15])
        // Both at their most.
        XCTAssertEqual(lengths(150), [.calm: 30, .play: 90, .windDown: 30])
        XCTAssertEqual(lengths(200), [.calm: 30, .play: 140, .windDown: 30])
    }

    /// The evening's wind-down runs to 45 minutes.
    func testBeforeTheNightTheWindDownRunsTo45() {
        XCTAssertEqual(lengths(120, beforeNight: true), [.calm: 24, .play: 60, .windDown: 36])
        XCTAssertEqual(lengths(150, beforeNight: true), [.calm: 30, .play: 75, .windDown: 45])
        XCTAssertEqual(lengths(240, beforeNight: true), [.calm: 30, .play: 165, .windDown: 45])
        // A nap's window keeps its 30.
        XCTAssertEqual(lengths(240)[.windDown], 30)
    }

    /// Under a 20-minute middle there are two zones: calm start keeps its
    /// length, at most 40 % of the window, and wind down takes the rest.
    func testAShortMiddleLeavesTwoZones() {
        XCTAssertEqual(lengths(44), [.calm: 10, .windDown: 34])
        XCTAssertEqual(lengths(40), [.calm: 10, .windDown: 30])
        XCTAssertEqual(lengths(20), [.calm: 8, .windDown: 12])
        XCTAssertEqual(BabyEnergy.zones(window: .init(start: 600, end: 644), beforeNight: false).map(\.zone),
                       [.calm, .windDown])
        // Calm start's edge does not move across the boundary.
        XCTAssertEqual(lengths(45)[.calm], lengths(44)[.calm])
    }

    /// Every length: contiguous zones that fill the window, in order.
    func testTheZonesFillTheWindowInOrder() {
        for minutes in 0...300 {
            for beforeNight in [false, true] {
                let window = SleepBasePlan.Slot(start: 500, end: 500 + minutes)
                let segments = BabyEnergy.zones(window: window, beforeNight: beforeNight)
                XCTAssertEqual(segments.first?.start, window.start, "\(minutes)")
                XCTAssertEqual(segments.last?.end, window.end, "\(minutes)")
                XCTAssertTrue(zip(segments, segments.dropFirst()).allSatisfy { $0.end == $1.start }, "\(minutes)")
                XCTAssertTrue(segments.allSatisfy { $0.minutes >= 0 }, "\(minutes)")
                XCTAssertEqual(segments.first?.zone, .calm)
                XCTAssertEqual(segments.last?.zone, .windDown)
            }
        }
    }

    /// Now is held inside the window; the zone it is in is the current one.
    func testNowIsHeldInsideTheWindow() {
        let window = SleepBasePlan.Slot(start: 600, end: 700)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 590).nowMinutes, 600)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 720).nowMinutes, 700)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 600).current.zone, .calm)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 619).current.zone, .calm)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 620).current.zone, .play)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 670).current.zone, .windDown)
        XCTAssertEqual(BabyEnergy(window: window, beforeNight: false, nowMinutes: 700).current.zone, .windDown)
        // No window at all is no crash.
        let none = BabyEnergy(window: .init(start: 600, end: 600), beforeNight: false, nowMinutes: 650)
        XCTAssertEqual(none.current.zone, .windDown)
    }

    // MARK: Every seeded day

    /// Every seed, every minute: the bar only in the awake states with a
    /// planned window, which is the "Planned time awake" row's; the line in
    /// a sleep and past the window; nothing elsewhere.
    func testEverySeededDayShowsEnergyByTheCardsState() {
        var seen = Set<String>()
        for scenario in SeedScenario.dayPlanScenarios.sorted(by: { "\($0)" < "\($1)" }) {
            walk(scenario.dayFixture) { minute, now in
                let label = "\(scenario) at \(minute)"
                let reading = BabyEnergy.read(now)
                var state = now.card.state
                if state == .gettingAcquainted {
                    // The first day's card keeps its words; past the planned start it is past.
                    switch now.card.next {
                    case .nap(_, true)?: state = .timeToSleep
                    case .night(let bedtime)? where now.today.nowMinutes > bedtime: state = .timeToSleep
                    default: break
                    }
                    if state == .timeToSleep { seen.insert("first day past") }
                }
                switch state {
                case .sleepRunning, .toppingUp:
                    XCTAssertEqual(reading, .sleeping, label)
                case .timeToSleep:
                    XCTAssertEqual(reading, .past, label)
                case .justWoke, .soon, .nextSleep, .gettingAcquainted:
                    guard !now.plan.abandoned, let next = now.card.next else {
                        XCTAssertNil(reading, label)
                        return
                    }
                    guard case .zones(let energy)? = reading else { return XCTFail(label) }
                    let start: Int
                    switch next {
                    case .nap(let minutes, _), .night(let minutes): start = minutes
                    }
                    XCTAssertEqual(energy.window.end, start, label)
                    XCTAssertEqual(energy.window.minutes, SleepCard.windowMinutes(before: start, plan: now.plan), label)
                    XCTAssertTrue(energy.window.contains(now.today.nowMinutes), label)
                    if case .awake(_, let planned?)? = SleepPlanList(now, summary: nil).top {
                        XCTAssertEqual(planned, energy.window.minutes, "\(label): the planned time awake row")
                    }
                    seen.insert("zones \(energy.segments.count)")
                default:
                    XCTAssertNil(reading, label)
                }
                if let reading { seen.insert("\(reading)".components(separatedBy: "(").first!) }
            }
        }
        XCTAssertTrue(seen.isSuperset(of: ["zones 3", "sleeping", "past", "first day past"]), "\(seen)")
    }

    // MARK: The plan in use

    /// One record set, read by the table and fitted: each bar is its own
    /// plan's window, and the two differ.
    func testItReadsThePlanTheReadingResolved() {
        let month = 6
        let row = SleepUsualTable.row(month: month)!  // six months is inside the table
        let schedule = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: nil,
                                             hintsOn: nil, correctedAgeMonths: month)
        let table = SleepBasePlan.make(row: row, schedule: schedule)
        // Seven full days with the second window 20 minutes longer and the
        // third 20 shorter: the same day sleep, which the age's range holds
        // tight at six months, spread differently over the windows.
        let shape = SleepDayShape(windows: table.windows.enumerated().map {
                                      $0.element.minutes + ($0.offset == 1 ? 20 : $0.offset == 2 ? -20 : 0)
                                  },
                                  naps: table.naps.map(\.minutes))
        let fit = SleepFit.read(shapes: Array(repeating: shape, count: 7))!
        // Awake after the first nap, on the table's plan. Yesterday's nap makes
        // today no first day, whose next window is always the age's usual one.
        let wake = table.wakeMinutes
        let firstNap = table.naps[0]
        let pieces = [SleepPiece(start: moment(-1, firstNap.start), end: moment(-1, firstNap.end), type: .nap),
                      SleepPiece(start: moment(-1, row.defaultBedtime), end: moment(0, wake), type: .night),
                      SleepPiece(start: moment(0, firstNap.start), end: moment(0, firstNap.end), type: .nap)]
        let at = moment(0, firstNap.end + 20)
        let rule = SleepJoinRule(schedule: schedule, correctedAgeMonths: month)
        let sleepToday = SleepToday.read(pieces: pieces, earliest: pieces.first, rule: rule,
                                         expectedNaps: table.napCount, now: at, calendar: calendar)
        func energy(_ fit: SleepFit?) -> (BabyEnergy, SleepNow)? {
            let now = SleepNow.read(today: sleepToday, row: row, schedule: schedule, fit: fit, scheduleCheckDue: false,
                                    newAge: nil, dismissed: [], memory: SleepCardMemory())
            guard case .zones(let energy)? = BabyEnergy.read(now) else { return nil }
            return (energy, now)
        }
        guard let (byTable, tableNow) = energy(nil), let (fitted, fittedNow) = energy(fit) else {
            return XCTFail("awake in a planned window in both modes")
        }
        // Both bars run from the nap's real end to their own plan's next nap.
        XCTAssertEqual(byTable.window.start, firstNap.end)
        XCTAssertEqual(fitted.window.start, firstNap.end)
        XCTAssertTrue(tableNow.plan.windows.contains(byTable.window), "\(tableNow.plan.windows)")
        XCTAssertTrue(fittedNow.plan.windows.contains(fitted.window), "\(fittedNow.plan.windows)")
        // The baby's window after the first nap is longer, and so is the bar's.
        XCTAssertGreaterThan(fitted.window.minutes, byTable.window.minutes)
        XCTAssertNotEqual(tableNow.plan.windows.map(\.minutes), fittedNow.plan.windows.map(\.minutes))
        XCTAssertNotEqual(byTable.window, fitted.window)
    }

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        let base = calendar.date(byAdding: .day, value: day + minutes / 1440, to: today)!
        let inDay = ((minutes % 1440) + 1440) % 1440
        return calendar.date(bySettingHour: inDay / 60, minute: inDay % 60, second: 0, of: base)!
    }

    /// Every minute of the fixture's day, read as the app reads it, the
    /// card's memory carried from one to the next.
    private func walk(_ fixture: SeedScenario.DayFixture, _ body: (Int, SleepNow) -> Void) {
        let month = fixture.extraDays < 0 ? fixture.ageMonths - 1 : fixture.ageMonths
        let schedule = SleepSchedule.resolve(wakeMinutes: fixture.storedTimes?.wake,
                                             bedtimeMinutes: fixture.storedTimes?.bedtime,
                                             napCountManual: nil, hintsOn: nil, correctedAgeMonths: month)
        let row = SleepUsualTable.row(month: month)
        let rule = SleepJoinRule(schedule: schedule, correctedAgeMonths: month)
        let naps = SleepBasePlan.make(row: row, schedule: schedule).napCount
        let dated = fixture.pieces.map { piece in
            (start: moment(piece.day, piece.start), end: piece.end.map { moment(piece.day, $0) }, type: piece.type)
        }
        var memory = SleepCardMemory()
        for minute in 0...1439 {
            let at = moment(0, minute)
            var all: [SleepPiece] = []
            for piece in dated where piece.start <= at {
                all.append(SleepPiece(start: piece.start, end: piece.end.flatMap { $0 <= at ? $0 : nil }, type: piece.type))
            }
            if !fixture.keepsEveryTimer {
                let running = all.filter { $0.end == nil }.sorted { $0.start < $1.start }.dropLast()
                all = all.map { running.contains($0) ? SleepPiece(start: $0.start, end: at, type: $0.type) : $0 }
            }
            let earliest = all.min { $0.start < $1.start }
            let sleepToday = SleepToday.read(pieces: all, earliest: earliest, rule: rule, expectedNaps: naps,
                                             now: at, calendar: calendar)
            let now = SleepNow.read(today: sleepToday, row: row, schedule: schedule, fit: nil, scheduleCheckDue: false,
                                    newAge: nil, dismissed: [], memory: memory)
            memory = now.memory
            body(minute, now)
        }
    }
}

private extension SleepBasePlan.Slot {
    func contains(_ minute: Int) -> Bool { start <= minute && minute <= end }
}
