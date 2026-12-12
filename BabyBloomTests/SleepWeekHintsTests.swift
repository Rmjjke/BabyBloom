import XCTest
import SwiftData
@testable import BabyBloom

/// "Fewer naps may suit": both edges of the days and of the share, the
/// age's range, the parent's own count; and the rest of a "no".
final class SleepNapTransitionTests: XCTestCase {

    private let row8 = SleepUsualTable.row(month: 8)!

    /// 8 months on 06:30 to 20:00, as the transition's seed.
    private func schedule(naps: Int? = nil, month: Int = 8, wake: Int = 390, bedtime: Int = 1200) -> SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: wake, bedtimeMinutes: bedtime, napCountManual: naps, hintsOn: nil,
                              correctedAgeMonths: month)
    }

    private func day(_ naps: [Int]) -> SleepDayShape {
        SleepDayShape(windows: Array(repeating: 150, count: naps.count + 1), naps: naps)
    }

    private let onPlan = [60, 60, 40], fewer = [70, 70]

    private func offer(_ days: [[Int]], planNaps: Int = 3, row: SleepUsualRow? = nil,
                       schedule: SleepSchedule? = nil) -> SleepNapTransition.Offer? {
        SleepNapTransition.offer(shapes: days.map(day), planNaps: planNaps, row: row ?? row8,
                                 schedule: schedule ?? self.schedule())
    }

    func testTheSeedsDayCarriesTheLowerCount() {
        XCTAssertTrue(SleepBasePlan.make(row: row8, schedule: schedule(naps: 2)).napCountFits)
        XCTAssertTrue(SleepBasePlan.make(row: row8, schedule: schedule(naps: 3)).napCountFits)
    }

    func testTwoFullDaysAreNotEnoughAndThreeAre() {
        XCTAssertNil(offer([fewer, fewer]))
        XCTAssertEqual(offer([fewer, fewer, onPlan]), .init(from: 3, to: 2), "2 of 3 is over 60 %")
        XCTAssertNil(offer([fewer, onPlan, onPlan]), "1 of 3 is under 60 %")
    }

    func testThreeOfFiveIs60PercentAndTwoIsNot() {
        XCTAssertEqual(offer([fewer, onPlan, fewer, onPlan, fewer]), .init(from: 3, to: 2))
        XCTAssertNil(offer([fewer, onPlan, fewer, onPlan, onPlan]))
    }

    func testOnlyTheLastFiveFullDaysCount() {
        // Two older days with fewer naps fall out of the five read.
        XCTAssertNil(offer([fewer, fewer, fewer, onPlan, fewer, onPlan, onPlan]))
        XCTAssertEqual(offer([onPlan, onPlan, fewer, onPlan, fewer, onPlan, fewer]), .init(from: 3, to: 2))
    }

    func testALastNapUnder15MinutesCountsAsTheDayLosingIt() {
        let short = [60, 60, 14], counted = [60, 60, 15]
        XCTAssertEqual(offer([short, short, onPlan]), .init(from: 3, to: 2))
        XCTAssertNil(offer([counted, counted, onPlan]))
    }

    func testTheLowerCountHasToBeInsideTheAgesRange() {
        // 5 months: 3 to 4 naps, so 2 is outside.
        let row5 = SleepUsualTable.row(month: 5)!
        XCTAssertNil(offer([fewer, fewer, fewer], row: row5, schedule: schedule(month: 5)))
        // 8 months on 4 naps: 3 is inside.
        XCTAssertEqual(offer([onPlan, onPlan, onPlan], planNaps: 4), .init(from: 4, to: 3))
        XCTAssertNil(offer([[], [], []], planNaps: 1, row: SleepUsualTable.row(month: 18)!,
                           schedule: schedule(month: 18)), "no age's range holds 0 naps, so 1 never goes to 0")
    }

    func testTheLowerCountHasToFitTheSchedulesDay() throws {
        // A day that 3 naps carry at 8 months and 2 cannot.
        func fits(_ wake: Int, _ bedtime: Int, _ naps: Int) -> Bool {
            SleepBasePlan.make(row: row8, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps).napCountFits
        }
        let days = [300, 390].flatMap { wake in stride(from: 1000, through: 1410, by: 5).map { (wake, $0) } }
        let (wake, bedtime) = try XCTUnwrap(days.first { fits($0.0, $0.1, 3) && !fits($0.0, $0.1, 2) })
        XCTAssertNil(offer([fewer, fewer, fewer], schedule: schedule(wake: wake, bedtime: bedtime)))
    }

    func testNoRowNoOffer() {
        XCTAssertNil(SleepNapTransition.offer(shapes: [fewer, fewer, fewer].map(day), planNaps: 3, row: nil,
                                              schedule: schedule()))
    }

    // MARK: The rest of a "no"

    func testANoRestsItsHintThroughTheSixDatesAfterIt() throws {
        let calendar = Calendar(identifier: .gregorian)
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 14)))
        func rests(_ daysAgo: Int) -> Bool {
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
            return SleepWeekMemory(declined: [.fewerNaps: date]).rests(.fewerNaps, today: today, calendar: calendar)
        }
        XCTAssertTrue(rests(0))
        XCTAssertTrue(rests(6))
        XCTAssertFalse(rests(7))
        XCTAssertFalse(rests(-1), "a date ahead of today holds nothing")
        XCTAssertFalse(SleepWeekMemory().rests(.fewerNaps, today: today, calendar: calendar))
    }
}

/// The hints 9-12 on the seeds: after the eight, only on a calm moment,
/// the three dismissals of each, the fitted mode only, and the levers.
@MainActor
final class SleepWeekHintsSeedTests: XCTestCase {

    private let calendar = Calendar.current
    private var stores: [SeededStore] = []
    private var suiteName = ""
    private var suite: UserDefaults!
    private var settings: SleepPlanDeviceSettings!

    override func setUp() {
        super.setUp()
        suiteName = "SleepWeekHintsSeedTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        settings.markScheduleCheckDone()
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        stores.removeAll()
        super.tearDown()
    }

    private func store(_ scenario: SeedScenario, manualNaps: Int? = nil) throws -> SeededStore {
        let store = try SeededStore(scenario, at: "2026-11-30T12:35:00")
        if let manualNaps { store.baby.sleepNapCountManual = manualNaps }
        stores.append(store)
        return store
    }

    private func week(_ store: SeededStore) -> SleepWeek {
        SleepWeek.read(in: store.context, baby: store.baby, now: store.now, calendar: calendar)
    }

    private func minute(_ minute: Int, of store: SeededStore) -> Date {
        calendar.startOfDay(for: store.now).addingTimeInterval(TimeInterval(minute * 60))
    }

    /// The notice as Home reads it, in the fitted mode unless told.
    private func notice(_ store: SeededStore, at now: Date, mode: SleepPlanMode = .fitted) throws -> SleepNotice? {
        let plan = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: mode, now: now))
        return settings.readNow(today: plan.today, babyID: store.baby.id, correctedMonth: plan.month,
                                schedule: { store.baby.sleepSchedule(correctedAgeMonths: $0) }, fit: plan.fit,
                                week: mode == .fitted ? week(store) : nil).notice
    }

    /// The first moment of the day, every 5 minutes, that shows a hint of `kind`.
    private func firstMoment(_ store: SeededStore, showing kind: SleepHint.Kind) throws -> (Date, SleepHint) {
        for minute in stride(from: 0, to: 1440, by: 5) {
            let now = self.minute(minute, of: store)
            if case .hint(let hint)? = try notice(store, at: now), hint.kind == kind { return (now, hint) }
        }
        XCTFail("no moment of the day shows \(kind)")
        throw NotShown()
    }

    private struct NotShown: Error {}

    private func model(_ store: SeededStore, mode: SleepPlanMode = .fitted) -> HomeSleepModel {
        let week = self.week(store)
        return HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                              mode: { mode }, week: { _, _ in week })
    }

    // MARK: The order

    /// Every minute of each seed's day: when one of the eight holds, it is
    /// the hint, dismissed or not none of the week's shows; when none
    /// holds, dismissing the eight changes nothing.
    func testTheWeeksHintsNeverShowWhileOneOfTheEightHolds() throws {
        let seeds: [(SeedScenario, Int?, SleepHint.Kind?)] = [
            (.calmAndHint1, nil, nil), (.bedtimeShift, nil, .weekBedtime), (.napTransition, 3, .fewerNaps),
            (.wakeShift, nil, .weekWake), (.wakeSpread, nil, .weekWake), (.bedtimeAdvice, nil, .bedtimeAdvice),
        ]
        let eight = Set(SleepHint.Kind.allCases.filter { !$0.isOfTheWeek })
        for (scenario, manualNaps, expected) in seeds {
            let store = try store(scenario, manualNaps: manualNaps)
            let reading = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: .fitted,
                                                         now: store.now))
            let (row, schedule, fit) = (reading.row, reading.schedule, reading.fit)
            let pieces = try store.entries().map(SleepPiece.init)
            let earliest = pieces.first { !SleepToday.hasNoLength($0) }
            let rule = SleepJoinRule(schedule: schedule, correctedAgeMonths: reading.month)
            let naps = SleepBasePlan.make(row: row, schedule: schedule, fit: fit).napCount
            let input = SleepWeekInput(week: week(store), today: calendar.startOfDay(for: store.now),
                                       calendar: calendar)
            var memory = SleepCardMemory()
            var (dayMinutes, shown) = (0, Set<SleepHint.Kind>())
            for minute in 0 ..< 1440 {
                let today = SleepToday.read(pieces: pieces, earliest: earliest, rule: rule, expectedNaps: naps,
                                            now: self.minute(minute, of: store), calendar: calendar)
                let now = SleepNow.read(today: today, row: row, schedule: schedule, fit: fit, scheduleCheckDue: false,
                                        newAge: nil, dismissed: [], memory: memory)
                memory = now.memory
                func hint(_ dismissed: Set<SleepHint.Kind>, _ week: SleepWeekInput?) -> SleepHint? {
                    var kept = memory
                    return SleepHint.read(state: now.card.state, today: today, plan: now.plan, row: row,
                                          schedule: schedule, fit: fit, dismissed: dismissed, memory: &kept, week: week)
                }
                let ofTheDay = hint([], nil), withWeek = hint([], input), eightDismissed = hint(eight, input)
                if let ofTheDay {
                    dayMinutes += 1
                    XCTAssertEqual(withWeek, ofTheDay, "\(scenario) \(minute)")
                    XCTAssertNil(eightDismissed, "\(scenario) \(minute): \(ofTheDay) holds")
                } else {
                    XCTAssertEqual(withWeek, eightDismissed, "\(scenario) \(minute)")
                    if let withWeek {
                        XCTAssertTrue(withWeek.kind.isOfTheWeek)
                        shown.insert(withWeek.kind)
                    }
                }
            }
            if let expected {
                XCTAssertTrue(shown.contains(expected), "\(scenario) shows \(expected) on a calm minute: \(shown)")
            } else {
                XCTAssertGreaterThan(dayMinutes, 0, "\(scenario): hint 1 is due")
            }
        }
    }

    /// The gate is Home's: the table's mode never asks for the week, so
    /// the four have nothing to read, whatever holds of the eight.
    func testTheTablesModeShowsNoneOfTheWeeksHints() throws {
        let store = try store(.bedtimeShift)
        let (moment, hint) = try firstMoment(store, showing: .weekBedtime)
        let week = self.week(store)
        var asked = 0
        func model(_ mode: SleepPlanMode) -> HomeSleepModel {
            HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                           mode: { mode }, week: { _, _ in asked += 1; return week })
        }
        let table = model(.table)
        table.refresh(now: moment)
        XCTAssertEqual(asked, 0)
        if case .hint(let shown)? = table.reading?.now.notice { XCTAssertFalse(shown.kind.isOfTheWeek) }
        let fitted = model(.fitted)
        fitted.refresh(now: moment)
        XCTAssertEqual(asked, 1)
        XCTAssertEqual(fitted.reading?.now.notice, .hint(hint))
    }

    func testTheHandSetCountIsOnlyOffered() throws {
        let store = try store(.napTransition, manualNaps: 3)
        let (moment, hint) = try firstMoment(store, showing: .fewerNaps)
        XCTAssertEqual(hint, .fewerNaps(.init(from: 3, to: 2)))
        let plan = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: .fitted, now: moment))
        XCTAssertEqual(plan.plan.base.napCount, 3)
        XCTAssertEqual(store.baby.sleepNapCountManual, 3)
    }

    // MARK: The three dismissals

    /// Hide for Today, Don't Show Such, and the "no" where the hint has one.
    func testEachOfTheWeeksHintsHasItsThreeDismissals() throws {
        let seeds: [(SeedScenario, Int?, SleepHint.Kind)] = [
            (.napTransition, 3, .fewerNaps), (.bedtimeShift, nil, .weekBedtime),
            (.wakeShift, nil, .weekWake), (.bedtimeAdvice, nil, .bedtimeAdvice),
        ]
        for (scenario, manualNaps, kind) in seeds {
            let store = try store(scenario, manualNaps: manualNaps)
            let (moment, hint) = try firstMoment(store, showing: kind)
            func kindShown(at now: Date = moment) throws -> Bool {
                if case .hint(let shown)? = try notice(store, at: now) { return shown.kind == kind }
                return false
            }
            let model = self.model(store)
            model.refresh(now: moment)
            XCTAssertEqual(model.reading?.now.notice, .hint(hint), "\(scenario)")

            model.hideForToday(kind, now: moment)
            XCTAssertFalse(try kindShown(), "\(kind) hidden for today")
            XCTAssertTrue(settings.isDismissed(kind.rawValue, on: moment))
            XCTAssertFalse(settings.isDismissed(kind.rawValue, on: moment.addingTimeInterval(86_400)))
            settings.resetWeekHints(babyID: store.baby.id)
            XCTAssertTrue(try kindShown(), "\(kind) back after the reset")

            model.refresh(now: moment)
            model.turnOff(kind, now: moment)
            XCTAssertFalse(try kindShown(), "\(kind) turned off")
            XCTAssertTrue(settings.hiddenHints.contains(kind.rawValue))
            settings.clearDismissal(kind.rawValue)
            settings.resetWeekHints(babyID: store.baby.id)
            XCTAssertTrue(try kindShown(), "\(kind) back once turned on")

            model.refresh(now: moment)
            model.decline(hint, now: moment)
            XCTAssertFalse(try kindShown(), "\(kind) after its no")
            XCTAssertFalse(settings.hiddenHints.contains(kind.rawValue), "a no is not a hidden hint")
            XCTAssertFalse(settings.isDismissed(kind.rawValue, on: moment), "a no is not Hide for Today")
            settings.resetWeekHints(babyID: store.baby.id)
            XCTAssertTrue(try kindShown(), "\(kind) back after the reset")
        }
    }

    // MARK: The actions

    /// Each action stores the schedule it names, from Home, and the hint it
    /// answered has nothing left to say.
    func testTheActionsStoreTheirSchedule() throws {
        let naps = try store(.napTransition, manualNaps: 3)
        let (napsMoment, napsHint) = try firstMoment(naps, showing: .fewerNaps)
        guard case .fewerNaps(let offer) = napsHint else { return XCTFail("\(napsHint)") }
        let napsModel = model(naps)
        napsModel.refresh(now: napsMoment)
        napsModel.setNaps(offer.to, now: napsMoment)
        XCTAssertEqual(naps.baby.sleepNapCountManual, offer.to)
        if case .hint(let shown)? = try notice(naps, at: napsMoment) { XCTAssertNotEqual(shown.kind, .fewerNaps) }

        let wake = try store(.wakeShift)
        let (wakeMoment, wakeHint) = try firstMoment(wake, showing: .weekWake)
        guard case .weekWake(.shift(_, let wakeMinutes, let bedtimeMinutes)) = wakeHint else {
            return XCTFail("\(wakeHint)")
        }
        let wakeModel = model(wake)
        wakeModel.refresh(now: wakeMoment)
        wakeModel.moveBoth(wake: wakeMinutes, bedtime: bedtimeMinutes, now: wakeMoment)
        XCTAssertEqual(wake.baby.sleepWakeMinutes, wakeMinutes)
        XCTAssertEqual(wake.baby.sleepBedtimeMinutes, bedtimeMinutes)
        if case .hint(let shown)? = try notice(wake, at: wakeMoment) { XCTAssertNotEqual(shown.kind, .weekWake) }
    }

    func testHideForTodayOnTheBedtimeShiftIsAlsoItsNo() throws {
        let store = try store(.bedtimeShift)
        let (moment, hint) = try firstMoment(store, showing: .weekBedtime)
        guard case .weekBedtime(let shift) = hint else { return XCTFail("\(hint)") }
        let model = self.model(store)
        model.refresh(now: moment)
        model.hideForToday(.weekBedtime, now: moment)
        XCTAssertEqual(settings.bedtimeDecline(babyID: store.baby.id, scheduleBedtimeMinutes: shift.scheduleBedtimeMinutes),
                       .init(scheduleBedtimeMinutes: shift.scheduleBedtimeMinutes, gapMinutes: shift.gapMinutes))
        // Once today's dismissal is gone the same gap stays answered: it has
        // to grow by 10 minutes to come back.
        settings.clearDismissal(SleepHint.Kind.weekBedtime.rawValue)
        if case .hint(let shown)? = try notice(store, at: moment) { XCTAssertNotEqual(shown.kind, .weekBedtime) }
    }

    func testTheWakeSpreadHasNoNo() throws {
        let store = try store(.wakeSpread)
        let (moment, hint) = try firstMoment(store, showing: .weekWake)
        guard case .weekWake(.spread) = hint else { return XCTFail("\(hint)") }
        settings.declineWeekHint(hint, on: moment, babyID: store.baby.id)
        XCTAssertEqual(try notice(store, at: moment), .hint(hint))
    }

    func testTheAdvicesFirstShowingIsKept() throws {
        let store = try store(.bedtimeAdvice)
        let (moment, hint) = try firstMoment(store, showing: .bedtimeAdvice)
        let model = self.model(store)
        model.refresh(now: moment)
        XCTAssertNil(settings.bedtimeAdviceShown(babyID: store.baby.id))
        model.wasOnScreen(.hint(hint))
        let shown = try XCTUnwrap(settings.bedtimeAdviceShown(babyID: store.baby.id))
        XCTAssertTrue(calendar.isDate(shown, inSameDayAs: moment))
        XCTAssertEqual(try notice(store, at: moment), .hint(hint), "it stays through the date it first showed")
    }

    /// Home's own week, read from the store: the advice's first date is
    /// written once it has been on Home, not when the reading finds it.
    func testWithTheStoredWeekTheAdvicesDateIsWrittenOnlyOnceOnHome() throws {
        SleepWeekCache.shared.reset()
        let store = try store(.bedtimeAdvice)
        let (moment, hint) = try firstMoment(store, showing: .bedtimeAdvice)
        let model = HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                                   mode: { .fitted })
        model.refresh(now: moment)
        XCTAssertEqual(model.reading?.now.notice, .hint(hint))
        XCTAssertEqual(model.reading?.mode, .fitted)
        XCTAssertNotNil(model.reading?.fitStatus)
        XCTAssertNil(settings.bedtimeAdviceShown(babyID: store.baby.id))
        model.refresh(now: moment.addingTimeInterval(60))
        XCTAssertNil(settings.bedtimeAdviceShown(babyID: store.baby.id), "a second reading writes nothing either")
        model.wasOnScreen(.hint(hint))
        let shown = try XCTUnwrap(settings.bedtimeAdviceShown(babyID: store.baby.id))
        XCTAssertTrue(calendar.isDate(shown, inSameDayAs: moment))
    }

    func testTheTablesReadingHasNoFitStatus() throws {
        let store = try store(.bedtimeAdvice)
        let model = HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                                   mode: { .table })
        model.refresh(now: store.now)
        XCTAssertEqual(model.reading?.mode, .table)
        XCTAssertNil(model.reading?.fitStatus)
    }

    // MARK: Levers

    func testTheLeversSetTheMemoryAndTheResetClearsIt() throws {
        let store = try store(.bedtimeShift)
        let arguments = try XCTUnwrap(UserDefaults(suiteName: suiteName + ".arguments"))
        defer { arguments.removePersistentDomain(forName: suiteName + ".arguments") }
        arguments.set("fewerNaps=2, weekWake=7,bedtimeAdvice=0,adviceShown=6,weekBedtime=1,later=3", forKey: "BBRhythmHintNoDaysAgo")
        arguments.set(30, forKey: "BBRhythmHintNoGap")
        settings.hide(SleepHint.Kind.weekWake.rawValue)
        settings.applyWeekHintLevers(in: store.context, arguments: arguments, now: store.now, calendar: calendar)

        let bedtime = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, now: store.now)).schedule
            .bedtimeMinutes
        let memory = settings.weekMemory(babyID: store.baby.id, scheduleBedtimeMinutes: bedtime, calendar: calendar)
        let today = calendar.startOfDay(for: store.now)
        func daysAgo(_ date: Date?) -> Int? {
            date.flatMap { calendar.dateComponents([.day], from: $0, to: today).day }
        }
        XCTAssertEqual(daysAgo(memory.declined[.fewerNaps]), 2)
        XCTAssertEqual(daysAgo(memory.declined[.weekWake]), 7)
        XCTAssertEqual(daysAgo(memory.declined[.bedtimeAdvice]), 0)
        XCTAssertNil(memory.declined[.weekBedtime], "the bedtime's no is a gap, not a date")
        XCTAssertEqual(daysAgo(memory.adviceShown), 6)
        XCTAssertEqual(memory.bedtimeDecline, .init(scheduleBedtimeMinutes: bedtime, gapMinutes: 30))
        XCTAssertTrue(memory.rests(.fewerNaps, today: today, calendar: calendar))
        XCTAssertFalse(memory.rests(.weekWake, today: today, calendar: calendar))

        arguments.set(true, forKey: "BBRhythmHintReset")
        arguments.removeObject(forKey: "BBRhythmHintNoDaysAgo")
        arguments.removeObject(forKey: "BBRhythmHintNoGap")
        settings.applyWeekHintLevers(in: store.context, arguments: arguments, now: store.now, calendar: calendar)
        XCTAssertEqual(settings.weekMemory(babyID: store.baby.id, scheduleBedtimeMinutes: bedtime, calendar: calendar),
                       SleepWeekMemory())
        XCTAssertFalse(settings.hiddenHints.contains(SleepHint.Kind.weekWake.rawValue))
    }

    func testTheGapLeverHoldsTheBedtimeShiftBack() throws {
        let store = try store(.bedtimeShift)
        let (moment, _) = try firstMoment(store, showing: .weekBedtime)
        let arguments = try XCTUnwrap(UserDefaults(suiteName: suiteName + ".gap"))
        defer { arguments.removePersistentDomain(forName: suiteName + ".gap") }
        arguments.set(30, forKey: "BBRhythmHintNoGap")
        settings.applyWeekHintLevers(in: store.context, arguments: arguments, now: store.now, calendar: calendar)
        if case .hint(let hint)? = try notice(store, at: moment) { XCTAssertNotEqual(hint.kind, .weekBedtime) }
        arguments.set(19, forKey: "BBRhythmHintNoGap")
        settings.applyWeekHintLevers(in: store.context, arguments: arguments, now: store.now, calendar: calendar)
        if case .hint(let hint)? = try notice(store, at: moment) {
            XCTAssertEqual(hint.kind, .weekBedtime, "a no at 19 minutes: 30 is past 19 + 10")
        } else {
            XCTFail("the bedtime shift is back")
        }
    }
}
