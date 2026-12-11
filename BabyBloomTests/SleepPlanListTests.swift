import XCTest
@testable import BabyBloom

/// What the day-plan screen lists, walked minute by minute over every
/// launch seed's day, against the Home card read at the same moment; the
/// day that ended, while its night lasts; and the words the screen shows.
final class SleepPlanListTests: XCTestCase {

    private let calendar = Calendar.current
    private let today = Calendar.current.startOfDay(for: AppClock.parse("2026-11-30T12:00:00")!)

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        let base = calendar.date(byAdding: .day, value: day + minutes / 1440, to: today)!
        let inDay = minutes % 1440
        return calendar.date(bySettingHour: inDay / 60, minute: inDay % 60, second: 0, of: base)!
    }

    /// The records as the seed writes them at `now`: none that starts later,
    /// one that ends later still running, and one timer at a time.
    private func pieces(_ fixture: [(start: Date, end: Date?, type: SleepEntry.SleepType)], keepsEveryTimer: Bool,
                        at now: Date) -> [SleepPiece] {
        var pieces: [SleepPiece] = []
        for piece in fixture where piece.start <= now {
            pieces.append(SleepPiece(start: piece.start, end: piece.end.flatMap { $0 <= now ? $0 : nil }, type: piece.type))
        }
        guard !keepsEveryTimer else { return pieces }
        let running = pieces.filter { $0.end == nil }.sorted { $0.start < $1.start }.dropLast()
        return pieces.map { piece in
            running.contains(piece) ? SleepPiece(start: piece.start, end: now, type: piece.type) : piece
        }
    }

    private struct Moment {
        let minute: Int
        let now: SleepNow
        let summary: SleepDaySummary?
        let schedule: SleepSchedule
        let row: SleepUsualRow?
        /// Today's naps as the sleep day files them, overlaps counted once, in
        /// whole minutes.
        let sleepDayMinutes: Int
        var list: SleepPlanList { SleepPlanList(now, summary: summary) }
        var card: SleepCardContent { SleepCardContent(now, schedule: schedule) }
        var content: DayPlanContent { DayPlanContent(list, card: card) }
    }

    /// Every minute from `from` to `to` (past 1440 is the next day), read as
    /// the app reads it, the card's memory carried from one to the next.
    private func walk(_ fixture: SeedScenario.DayFixture, from: Int = 0, to: Int = 1439, napCount: Int? = nil,
                      _ body: (Moment) -> Void) {
        // The day before a new age is still the month before.
        let month = fixture.extraDays < 0 ? fixture.ageMonths - 1 : fixture.ageMonths
        let schedule = SleepSchedule.resolve(wakeMinutes: fixture.storedTimes?.wake,
                                             bedtimeMinutes: fixture.storedTimes?.bedtime,
                                             napCountManual: napCount, hintsOn: nil, correctedAgeMonths: month)
        let row = SleepUsualTable.row(month: month)
        let rule = SleepJoinRule(schedule: schedule, correctedAgeMonths: month)
        let naps = SleepBasePlan.make(row: row, schedule: schedule).napCount
        let dated = fixture.pieces.map { piece in
            (start: moment(piece.day, piece.start), end: piece.end.map { moment(piece.day, $0) }, type: piece.type)
        }
        var memory = SleepCardMemory()
        for minute in from...to {
            let at = moment(0, minute)
            let all = pieces(dated, keepsEveryTimer: fixture.keepsEveryTimer, at: at)
            let earliest = all.min { $0.start < $1.start }
            let today = SleepToday.read(pieces: all, earliest: earliest, rule: rule, expectedNaps: naps,
                                        now: at, calendar: calendar)
            let now = SleepNow.read(today: today, row: row, schedule: schedule, fit: nil, scheduleCheckDue: false,
                                    newAge: nil, dismissed: [], memory: memory)
            memory = now.memory
            let summary = SleepDaySummary.read(pieces: all, earliest: earliest, row: row, schedule: schedule,
                                               fit: nil, rule: rule, expectedNaps: naps, now: at, calendar: calendar)
            let day = calendar.startOfDay(for: at)
            let sleepDay = SleepDays.make(SleepToday.hold(all, at: at), from: day, through: day, rule: rule,
                                          expectedNaps: naps, now: at, calendar: calendar)[0]
            body(Moment(minute: minute, now: now, summary: summary, schedule: schedule, row: row,
                        sleepDayMinutes: Int(asleep(sleepDay.naps, at: at) / 60)))
        }
    }

    /// Two timers left running together are one sleep, not two.
    private func asleep(_ naps: [SleepPiece], at now: Date) -> TimeInterval {
        var total: TimeInterval = 0
        var reach = Date.distantPast
        for nap in naps.sorted(by: { $0.start < $1.start }) {
            let end = nap.resolvedEnd(now: now)
            total += max(0, end.timeIntervalSince(max(nap.start, reach)))
            reach = max(reach, end)
        }
        return total
    }

    private func fixture(_ scenario: SeedScenario, night: SeedScenario.DayPiece? = nil) -> SeedScenario.DayFixture {
        var fixture = scenario.dayFixture
        if let night { fixture.pieces.append(night) }
        return fixture
    }

    private static let tonight = SeedScenario.DayPiece.night(0, 1170, 1440 + 420)

    /// The steps the engine took over a walk, and the balance results shown.
    private var traced = Set<SleepPlanStep>()
    private var results = Set<SleepPlanList.Balance.Result>()
    /// The carry-over step names two mechanisms; each must take effect.
    private var carriedOver = false
    private var nightTopUp = false

    private var approx: String { String(format: "dayplan.approx_fmt".l, "").trimmingCharacters(in: .whitespaces) }

    private func firstSleep(_ entries: [SleepPlanList.Entry]) -> SleepPlanList.Entry? {
        entries.first { if case .awake = $0 { return false }; return true }
    }

    private func matches(_ entry: SleepPlanList.Entry?, _ next: SleepDayPlan.NextSleep) -> Bool {
        switch (entry, next) {
        case (.nap(let start, _, _)?, .nap(let planned, _)): return start == planned
        case (.night(let bedtime, _)?, .night(let planned)): return bedtime == planned
        default: return false
        }
    }

    // MARK: The walk

    /// Every seed, every minute: the list is the card's state, its next sleep
    /// is the card's, planned values carry "≈" and logged ones do not.
    func testEverySeededDayAgreesWithTheCardAtEveryMinute() {
        for scenario in SeedScenario.dayPlanScenarios.sorted(by: { "\($0)" < "\($1)" }) {
            walk(fixture(scenario)) { moment in
                check(moment, "\(scenario) at \(moment.minute)")
            }
        }
        // Every step the sheet names for the engine is one the seeded days take.
        XCTAssertEqual(traced, SleepPlanStep.engineSteps)
        XCTAssertTrue(carriedOver, "yesterday's shortfall carried over")
        XCTAssertTrue(nightTopUp, "a short night's day sleep added")
    }

    /// The evening and the night after it, past midnight to the next morning.
    func testTheEveningAndTheNightAgreeWithTheCard() {
        for scenario in [SeedScenario.dayOnPlan, .dayAbandoned, .bedtimeEarly, .age37m] {
            walk(fixture(scenario, night: Self.tonight), from: 1080, to: 1440 + 600) { moment in
                check(moment, "\(scenario) + night at \(moment.minute)")
            }
        }
        XCTAssertFalse(results.isEmpty, "the sentence comes once the night has begun")
    }

    private func check(_ moment: Moment, _ label: String) {
        let (now, list) = (moment.now, moment.list)
        let card = now.card
        XCTAssertEqual(list.state, card.state, label)
        let content = moment.content

        switch card.state {
        case .sleepRunning, .toppingUp:
            guard case .asleep(let night, _)? = list.top else { return XCTFail("no asleep top: \(label)") }
            if night { XCTAssertTrue(list.next.isEmpty, label) }
        case .nightWaking, .earlyMorning, .seemsNotLogged, .dayNotStarted, .nightNotLogged:
            XCTAssertEqual(list.top, .settle, label)
            XCTAssertTrue(list.next.isEmpty, "nothing planned while something is unsettled: \(label)")
        case .timeToSleep:
            guard let next = card.next, case .timeToSleep(let due, _)? = list.top else {
                return XCTFail("no due sleep on top: \(label)")
            }
            XCTAssertEqual(due, next, label)
            XCTAssertFalse(matches(firstSleep(list.next), next), "the due sleep is not listed twice: \(label)")
        case .justWoke, .soon, .nextSleep, .gettingAcquainted:
            if let next = card.next {
                XCTAssertTrue(matches(firstSleep(list.next), next), "Next starts at the card's sleep: \(label)")
            }
        case .empty, .nightOnly:
            XCTAssertNil(list.top, label)
            if let next = card.next {
                XCTAssertTrue(matches(firstSleep(list.next), next), "Next starts at the card's sleep: \(label)")
            }
        }

        // Planned ahead, logged behind.
        XCTAssertTrue(list.next.allSatisfy(\.isPlanned), label)
        XCTAssertFalse(list.done.contains(where: \.isPlanned), label)
        for row in content.next {
            switch row {
            case .sleep(_, let time, let duration, _):
                XCTAssertTrue(time.shown.contains(approx), "\(time.shown): \(label)")
                if let duration { XCTAssertTrue(duration.shown.contains(approx), label) }
            case .awake(_, let value):
                XCTAssertTrue(value.shown.contains(approx), label)
            }
        }
        for row in content.done {
            switch row {
            case .sleep(_, let time, let duration, _):
                XCTAssertFalse(time.shown.contains(approx), "\(time.shown): \(label)")
                XCTAssertFalse(duration?.shown.contains(approx) ?? false, label)
            case .awake(_, let value):
                XCTAssertFalse(value.shown.contains(approx), label)
            }
        }
        // The logged naps in order, none still to come.
        let ends = list.done.compactMap { entry -> Int? in
            if case .nap(_, let end?, _) = entry { return end }
            return nil
        }
        XCTAssertEqual(ends, ends.sorted(), label)
        if moment.summary == nil { XCTAssertTrue(ends.allSatisfy { $0 <= now.today.nowMinutes }, label) }

        traced.formUnion(SleepPlanStep.trace(row: moment.row, facts: now.today.facts, plan: now.plan))
        carriedOver = carriedOver || now.plan.carryOverMinutes > 0
        nightTopUp = nightTopUp || now.plan.addedDaySleepMinutes > 0
        checkBalance(moment, label)
    }

    /// Ready from the plan: the ended day's total and its result once the
    /// night has begun, today's total so far before; none where the total is
    /// incomplete or there is nothing to read it against.
    private func checkBalance(_ moment: Moment, _ label: String) {
        let (list, card) = (moment.list, moment.now.card)
        defer {
            if let balance = list.balance {
                XCTAssertEqual(balance.usual, moment.row?.daySleep, label)
                XCTAssertEqual(balance.soft, card.weakEvidence, label)
                XCTAssertEqual(moment.content.balance?.rows.count, 2, label)
                XCTAssertEqual(moment.content.balance?.sentence != nil, balance.result != nil, label)
            } else {
                XCTAssertNil(moment.content.balance, label)
            }
        }
        // Spec states 5 and 10-14, whatever the state reads while a sleep runs.
        let hiddenIn: Set<SleepCard.State> = [.seemsNotLogged, .gettingAcquainted, .empty, .dayNotStarted,
                                              .nightNotLogged, .nightOnly]
        if hiddenIn.contains(card.state) || moment.row == nil {
            return XCTAssertNil(list.balance, label)
        }
        if let summary = moment.summary {
            guard !summary.abandoned, !summary.firstDay, !summary.nightOnly else {
                return XCTAssertNil(list.balance, label)
            }
            guard let balance = list.balance, let result = balance.result else {
                return XCTFail("no balance with its result once the night has begun: \(label)")
            }
            XCTAssertEqual(balance.daySleepMinutes, summary.daySleepMinutes, "the summary's own total: \(label)")
            let expected: SleepPlanList.Balance.Result = balance.daySleepMinutes > balance.usual.upperBound ? .above
                : balance.daySleepMinutes < balance.usual.lowerBound ? .below : .within
            XCTAssertEqual(result, expected, label)
            results.insert(result)
        } else if moment.now.plan.abandoned || moment.now.plan.base.isNightOnly
                    || moment.now.today.facts.history == .firstDay {
            XCTAssertNil(list.balance, label)
        } else {
            guard let balance = list.balance else { return XCTFail("no balance: \(label)") }
            XCTAssertNil(balance.result, "no sentence before the night: \(label)")
            XCTAssertEqual(balance.daySleepMinutes, moment.sleepDayMinutes, "the sleep day's total: \(label)")
        }
    }

    // MARK: Next and Done on a usual day

    func testTheUsualMorningListsTheDayAheadAndTheStretchBehind() throws {
        var seen = false
        walk(fixture(.dayOnPlan), from: 480, to: 480) { moment in
            let list = moment.list
            XCTAssertEqual(list.state, .nextSleep)
            XCTAssertEqual(list.done, [], "no nap yet, and the stretch under way is Now's")
            guard case .awake(let woke, let planned?)? = list.top else { return XCTFail("\(String(describing: list.top))") }
            XCTAssertEqual(woke, self.moment(0, 420))
            XCTAssertGreaterThan(planned, 0)
            // nap, window, nap, window, nap, window, night
            XCTAssertEqual(list.next.count, 7)
            guard case .night = list.next.last else { return XCTFail("the night ends the list") }
            seen = true
        }
        XCTAssertTrue(seen)
    }

    func testAfterTheSecondNapDoneHoldsTheLoggedDay() {
        walk(fixture(.dayOnPlan), from: 900, to: 900) { moment in
            XCTAssertEqual(moment.list.done, [
                .awake(minutes: 150, planned: false), .nap(start: 570, end: 645, planned: false),
                .awake(minutes: 135, planned: false), .nap(start: 780, end: 870, planned: false),
            ])
        }
    }

    /// The stretch before a running nap ends Done; what follows the nap is Next.
    func testARunningNapEndsDoneWithItsStretch() {
        walk(fixture(.dayOnPlan), from: 800, to: 800) { moment in
            let list = moment.list
            XCTAssertEqual(list.state, .sleepRunning)
            XCTAssertEqual(list.done.last, .awake(minutes: 135, planned: false))
            XCTAssertEqual(list.top, .asleep(night: false, startMinutes: 780))
            guard case .awake? = list.next.first else { return XCTFail("the window after the nap comes first") }
        }
    }

    func testAnAbandonedDayListsItsSleepsOnlyAndSaysSomeMayBeMissing() {
        var (noted, abandoned) = (false, false)
        walk(fixture(.dayAbandoned), from: 660, to: 1160) { moment in
            let list = moment.list
            if moment.now.plan.abandoned {
                abandoned = true
                XCTAssertEqual(list.done, [.nap(start: 570, end: 645, planned: false)], "\(moment.minute)")
            } else {
                XCTAssertEqual(list.done.first, .awake(minutes: 150, planned: false), "\(moment.minute)")
            }
            if list.notes.contains(.missing) { noted = true }
        }
        XCTAssertTrue(abandoned)
        XCTAssertTrue(noted)
    }

    /// Kept until a sleep is added since it came.
    func testTheMissingNoteGoesOnceASleepIsAdded() {
        var fixture = self.fixture(.dayAbandoned)
        fixture.pieces.append(SeedScenario.DayPiece(0, 1000, 1030))
        var before = false
        walk(fixture, from: 900, to: 1100) { moment in
            let noted = moment.list.notes.contains(.missing)
            if moment.minute < 1000 { before = before || noted }
            if moment.minute >= 1030 { XCTAssertFalse(noted, "\(moment.minute)") }
        }
        XCTAssertTrue(before)
    }

    /// An abandoned day keeps the plain plan, whose windows do not start at
    /// the logged wake: "Now" shows that wake and no planned time awake.
    func testAnAbandonedDaysNowHasTheWakeButNoPlannedTimeAwake() {
        var seen = false
        walk(fixture(.dayAbandoned), from: 930, to: 930) { moment in
            XCTAssertTrue(moment.now.plan.abandoned)
            XCTAssertTrue([.justWoke, .soon, .nextSleep].contains(moment.list.state), "\(moment.list.state)")
            XCTAssertEqual(moment.list.top, .awake(wokeUp: self.moment(0, 645), plannedAwakeMinutes: nil))
            let labels = moment.content.top?.parts.compactMap { part -> String? in
                if case .value(let value) = part { return value.label }
                return nil
            }
            XCTAssertEqual(labels, ["nextsleep.row_woke_up".l])
            seen = true
        }
        XCTAssertTrue(seen)
        walk(fixture(.dayOnPlan), from: 480, to: 480) { moment in
            XCTAssertFalse(moment.now.plan.abandoned)
            let labels = moment.content.top?.parts.compactMap { part -> String? in
                if case .value(let value) = part { return value.label }
                return nil
            }
            XCTAssertEqual(labels, ["nextsleep.row_woke_up".l, "dayplan.planned_awake".l], "a usual day keeps it")
        }
    }

    func testAnEmptyDayListsOnlyWhatIsStillAhead() {
        walk(fixture(.firstDay), from: 660, to: 660) { moment in
            let list = moment.list
            XCTAssertEqual(list.state, .empty)
            XCTAssertEqual(list.notes.first, .logWake)
            XCTAssertNil(list.top)
            guard case .nap(let start, _, _)? = list.next.first(where: { if case .nap = $0 { return true }; return false })
            else { return XCTFail("a nap still ahead") }
            XCTAssertGreaterThanOrEqual(start, 660)
        }
    }

    func testANightOnlyDayListsTheNightAlone() {
        walk(fixture(.age37m), from: 900, to: 900) { moment in
            let list = moment.list
            XCTAssertEqual(list.state, .nightOnly)
            XCTAssertEqual(list.notes, [.nightOnly])
            guard list.next.count == 1, case .night = list.next[0] else { return XCTFail("\(list.next)") }
            XCTAssertFalse(list.done.contains { if case .awake = $0 { return true }; return false },
                           "no stretches on a day with no naps to space")
        }
    }

    /// An applied early bedtime: the moved time, with the schedule's under it.
    func testAnAppliedEarlyBedtimeShowsTheSchedulesTimeUnderIt() {
        var shown: Int?
        walk(fixture(.bedtimeEarly), from: 900, to: 1100) { moment in
            let list = moment.list
            guard moment.now.plan.earlyBedtime?.applied == true,
                  SleepPlanRounding.rounded(moment.now.plan.bedtimeMinutes) != moment.now.plan.scheduleBedtimeMinutes,
                  case .night(_, let schedule)? = list.next.last else { return }
            XCTAssertEqual(schedule, 1170)
            let content = moment.content
            guard case .sleep(_, _, _, let under?)? = content.next.last else { return XCTFail("no footer") }
            XCTAssertEqual(under.label, "dayplan.row_in_schedule".l)
            shown = schedule
        }
        XCTAssertEqual(shown, 1170, "the seed applies an early bedtime in the afternoon")
        walk(fixture(.dayOnPlan), from: 900, to: 900) { moment in
            guard case .night(_, let schedule)? = moment.list.next.last else { return XCTFail() }
            XCTAssertNil(schedule, "a bedtime the plan did not move has nothing under it")
        }
    }

    // MARK: The day that ended

    func testTheSummaryComesWithTheNightAndLeavesAtTheMorning() throws {
        let fixture = self.fixture(.dayOnPlan, night: Self.tonight)
        var shown: [Int: SleepDaySummary?] = [:]
        walk(fixture, from: 1080, to: 1440 + 480) { moment in
            if [1169, 1171, 1439, 1440 + 60, 1440 + 359, 1440 + 400, 1440 + 421].contains(moment.minute) {
                shown[moment.minute] = moment.summary
            }
        }
        XCTAssertNil(shown[1169]!, "not before the night")
        let summary = try XCTUnwrap(shown[1171]!)
        XCTAssertEqual(summary.day, today)
        XCTAssertEqual(summary.wakeMinutes, 420)
        XCTAssertEqual(summary.naps.count, 3)
        XCTAssertEqual(summary.daySleepMinutes, 195)
        XCTAssertEqual(summary.awakeMinutes, 1170 - 420 - 195)
        XCTAssertFalse(summary.countsLoggedOnly)
        XCTAssertEqual(shown[1439]!, summary)
        XCTAssertEqual(shown[1440 + 60]!, summary, "past midnight it is still the day that ended")
        XCTAssertEqual(shown[1440 + 359]!, summary)
        XCTAssertEqual(shown[1440 + 400]!, summary, "a night still going past the edge keeps it")
        XCTAssertNil(shown[1440 + 421]!, "gone at the morning wake")
    }

    /// During the night, Done is the day that ended, with the stretch before
    /// the night, even after midnight.
    func testDuringTheNightDoneIsTheDayThatEnded() {
        walk(fixture(.dayOnPlan, night: Self.tonight), from: 1440 + 60, to: 1440 + 60) { moment in
            XCTAssertEqual(moment.list.done, [
                .awake(minutes: 150, planned: false), .nap(start: 570, end: 645, planned: false),
                .awake(minutes: 135, planned: false), .nap(start: 780, end: 870, planned: false),
                .awake(minutes: 135, planned: false), .nap(start: 1005, end: 1035, planned: false),
                .awake(minutes: 135, planned: false),
            ])
        }
    }

    /// A nap typed inside the night splits it; the night still starts at its
    /// first part, for the summary and for Done.
    func testANightSplitByANapStillStartsAtItsFirstPart() throws {
        var fixture = self.fixture(.dayOnPlan, night: .night(0, 1170, 1440 + 60))
        fixture.pieces += [SeedScenario.DayPiece(0, 1440 + 75, 1440 + 105), .night(0, 1440 + 120, 1440 + 420)]
        var summary: SleepDaySummary?
        walk(fixture, from: 1440 + 180, to: 1440 + 180) { moment in
            summary = moment.summary
            XCTAssertEqual(moment.list.done.last, .awake(minutes: 135, planned: false))
        }
        let ended = try XCTUnwrap(summary)
        XCTAssertEqual(ended.nightStartMinutes, 1170)
        XCTAssertEqual(ended.naps.count, 3)
        XCTAssertEqual(ended.awakeMinutes, 1170 - 420 - 195)
    }

    /// A night begun after midnight: a nap across midnight counts to its own
    /// end, and one begun after midnight counts too.
    func testANightBegunAfterMidnightKeepsTheNapsBeforeIt() throws {
        var fixture = self.fixture(.dayOnPlan, night: .night(0, 1500, 1440 + 420))
        fixture.pieces += [SeedScenario.DayPiece(0, 1410, 1460), SeedScenario.DayPiece(0, 1470, 1480)]
        var summary: SleepDaySummary?
        walk(fixture, from: 1440 + 120, to: 1440 + 120) { moment in
            summary = moment.summary
            XCTAssertEqual(Array(moment.list.done.suffix(4)), [
                .nap(start: 1410, end: 1460, planned: false), .awake(minutes: 10, planned: false),
                .nap(start: 1470, end: 1480, planned: false), .awake(minutes: 20, planned: false),
            ])
        }
        let ended = try XCTUnwrap(summary)
        XCTAssertEqual(ended.nightStartMinutes, 1500)
        XCTAssertEqual(ended.naps.count, 5)
        XCTAssertEqual(ended.daySleepMinutes, 195 + 50 + 10)
        XCTAssertEqual(ended.awakeMinutes, 1500 - 420 - 255)
    }

    func testAnAbandonedDaysSummaryCountsOnlyWhatWasLogged() throws {
        var summary: SleepDaySummary?
        walk(fixture(.dayAbandoned, night: Self.tonight), from: 1200, to: 1200) { moment in
            summary = moment.summary
            XCTAssertEqual(moment.list.done, [.nap(start: 570, end: 645, planned: false)])
        }
        let ended = try XCTUnwrap(summary)
        XCTAssertTrue(ended.abandoned)
        XCTAssertNil(ended.awakeMinutes)
        XCTAssertTrue(ended.countsLoggedOnly)
    }

    func testADayWithNoLoggedWakeHasNoTimeAwake() throws {
        var summary: SleepDaySummary?
        let naps = SeedScenario.naps(on: 0, ageMonths: 6)
        let fixture = SeedScenario.DayFixture(ageMonths: 6, pieces: SeedScenario.history(lastNight: []) + naps + [Self.tonight])
        walk(fixture, from: 1200, to: 1200) { summary = $0.summary }
        let ended = try XCTUnwrap(summary)
        XCTAssertNil(ended.wakeMinutes)
        XCTAssertNil(ended.awakeMinutes)
        XCTAssertTrue(ended.countsLoggedOnly)
    }

    // MARK: The words

    // MARK: Balance

    func testTheBalanceReadsTheDayThatEndedOnceItsNightHasBegun() {
        var seen = false
        walk(fixture(.dayOnPlan, night: Self.tonight), from: 1170, to: 1170) { moment in
            guard let balance = moment.list.balance, let summary = moment.summary else { return XCTFail("no balance") }
            XCTAssertEqual(balance.daySleepMinutes, summary.daySleepMinutes)
            XCTAssertNotNil(balance.result)
            let content = moment.content.balance
            XCTAssertEqual(content?.rows.map(\.label), ["dayplan.day_sleep".l, "dayplan.balance_usual".l])
            XCTAssertEqual(content?.rows.last?.value.shown.contains(self.approx), false, "the table's range has no sign")
            seen = true
        }
        walk(fixture(.dayOnPlan), from: 1169, to: 1169) { moment in
            guard let balance = moment.list.balance else { return XCTFail("no balance before the night") }
            XCTAssertNil(balance.result, "before the night the total still grows")
            XCTAssertNil(moment.content.balance?.sentence)
        }
        XCTAssertTrue(seen)
    }

    func testUnderFourMonthsTheSentenceIsTheSofterOne() {
        var seen = false
        walk(fixture(.age3m, night: Self.tonight), from: 1200, to: 1200) { moment in
            guard moment.now.card.weakEvidence, let balance = moment.content.balance else { return }
            XCTAssertEqual(balance.sentence, "dayplan.balance_soft".l)
            seen = true
        }
        XCTAssertTrue(seen, "the 3-month row is weak evidence")
    }

    func testANightOnlyOrAbandonedDayHasNoBalance() {
        walk(fixture(.age37m), from: 600, to: 600) { moment in
            XCTAssertEqual(moment.list.state, .nightOnly)
            XCTAssertNil(moment.list.balance)
        }
        var abandoned = false
        walk(fixture(.dayAbandoned)) { moment in
            guard moment.now.plan.abandoned else { return }
            XCTAssertNil(moment.list.balance, "at \(moment.minute)")
            abandoned = true
        }
        XCTAssertTrue(abandoned)
    }

    /// A running sleep reads as "asleep", not as the day's own state: the
    /// balance still stays away on a day with no naps and on the first day.
    func testNoBalanceThroughANoNapsDayOrTheFirstDayAndTheirNights() {
        let noNaps = SeedScenario.DayFixture(ageMonths: 20, pieces: SeedScenario.history(ageMonths: 20)
                                             + SeedScenario.naps(on: 0, ageMonths: 20) + [.night(0, 1200, 1440 + 420)])
        var napRan = false
        walk(noNaps, from: 420, to: 1440 + 360, napCount: 0) { moment in
            XCTAssertNil(moment.list.balance, "no naps at \(moment.minute)")
            napRan = napRan || moment.now.card.state == .sleepRunning
        }
        XCTAssertTrue(napRan, "a sleep ran on the no-naps day")
        let first = SeedScenario.DayFixture(ageMonths: 6, pieces: SeedScenario.naps(on: 0, ageMonths: 6) + [Self.tonight])
        var endedFirst = false
        walk(first, from: 420, to: 1440 + 360) { moment in
            XCTAssertNil(moment.list.balance, "first day at \(moment.minute)")
            endedFirst = endedFirst || moment.summary?.firstDay == true
        }
        XCTAssertTrue(endedFirst, "the first day's night has begun")
    }

    func testTheSummaryRowsAndTheirNote() {
        walk(fixture(.dayOnPlan, night: Self.tonight), from: 1200, to: 1200) { moment in
            let content = moment.content
            XCTAssertEqual(content.summary?.map(\.label), ["schedule.naps".l, "dayplan.day_sleep".l, "dayplan.time_awake".l])
            XCTAssertEqual(content.summary?.first?.value.shown, "3")
            XCTAssertNil(content.summaryNote)
        }
        walk(fixture(.dayAbandoned, night: Self.tonight), from: 1200, to: 1200) { moment in
            let content = moment.content
            XCTAssertEqual(content.summary?.map(\.label), ["schedule.naps".l, "dayplan.day_sleep".l])
            XCTAssertEqual(content.summaryNote, "dayplan.summary_note".l)
        }
    }

    /// The card's action is here too, with its words.
    func testTheCardsActionIsOnTheScreen() {
        var seen = Set<String>()
        for scenario in [SeedScenario.napMissed, .dayAbandoned, .napOverlong] {
            walk(fixture(scenario), from: 420, to: 1260) { moment in
                XCTAssertEqual(moment.content.action, moment.card.action, "\(scenario) at \(moment.minute)")
                if let action = moment.card.action { seen.insert(action.title) }
            }
        }
        XCTAssertFalse(seen.isEmpty, "some seeded moment has an action")
    }

    // MARK: Clock times before midnight

    func testANegativeMinuteIsOnTheDayBefore() throws {
        let day = moment(0, 0)
        XCTAssertEqual(SleepBasePlan.Slot.date(-240, on: day, calendar: calendar), moment(-1, 1200))
        XCTAssertEqual(SleepBasePlan.Slot.date(-1, on: day, calendar: calendar), moment(-1, 1439))
        XCTAssertEqual(SleepBasePlan.Slot.date(-1440, on: day, calendar: calendar), moment(-1, 0))
        XCTAssertEqual(SleepBasePlan.Slot.date(1500, on: day, calendar: calendar), moment(1, 60))
    }
}
