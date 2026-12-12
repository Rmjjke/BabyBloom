import XCTest
import SwiftData
@testable import BabyBloom

#if targetEnvironment(simulator)
/// The rhythm seeds, each read through the one full-day function the app
/// reads: which of its dates are full, and the shape each is named for.
@MainActor
final class SeedRhythmTests: XCTestCase {

    private let calendar = Calendar.current
    private let noon = "2026-11-30T12:35:00"
    /// The models read their values through their container; it lives as
    /// long as the test.
    private var stores: [SeededStore] = []

    private struct Seeded {
        let baby: Baby
        let pieces: [SleepPiece]
        let now: Date
        var terms: SleepBabyTerms { baby.sleepTerms }
    }

    private func seeded(_ scenario: SeedScenario, at time: String? = nil) throws -> Seeded {
        let store = try SeededStore(scenario, at: time ?? noon)
        stores.append(store)
        return Seeded(baby: store.baby, pieces: try store.entries().map(SleepPiece.init), now: store.now)
    }

    private func date(_ day: Int, of seeded: Seeded) -> Date {
        calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: seeded.now))!
    }

    /// The dates `-count` through today, oldest first; today is never full.
    private func days(_ seeded: Seeded, count: Int) -> [SleepHistoryDay] {
        SleepFullDay.days(seeded.pieces, from: date(-count, of: seeded), through: date(0, of: seeded),
                          baby: seeded.terms, now: seeded.now, calendar: calendar)
    }

    private func verdicts(_ seeded: Seeded, count: Int) -> [Bool] {
        days(seeded, count: count).dropLast().map(\.isFull)
    }

    /// Minutes from the date's midnight; the next date's times run past 1440.
    private func minutes(_ moment: Date, on day: Date) -> Int {
        Int((moment.timeIntervalSince(day) / 60).rounded())
    }

    /// The table's plan for a date, as the app makes it.
    private func plan(_ seeded: Seeded, on day: Date) -> SleepBasePlan {
        let terms = seeded.terms
        let month = terms.month(on: day)
        let schedule = SleepSchedule.resolve(wakeMinutes: terms.wakeMinutes, bedtimeMinutes: terms.bedtimeMinutes,
                                             napCountManual: terms.napCountManual, hintsOn: nil, correctedAgeMonths: month)
        return SleepBasePlan.make(row: SleepUsualTable.row(month: month), schedule: schedule)
    }

    /// A date's shape: its wake, its naps and its night start, in minutes.
    private struct Shape {
        var wake: Int?
        var naps: [(start: Int, end: Int)]
        var nightStart: Int?
        var lastStretch: Int? { nightStart.map { $0 - (naps.last?.end ?? wake ?? 0) } }
    }

    private func shapes(_ seeded: Seeded, count: Int) -> [Shape] {
        let all = days(seeded, count: count)
        return zip(all, all.dropFirst()).map { today, next in
            let day = today.day.date
            return Shape(wake: today.day.nights.filter { !$0.isRunning }.map(\.end).max().map { minutes($0, on: day) },
                         naps: today.day.naps.map { (minutes($0.start, on: day), minutes($0.resolvedEnd(now: seeded.now), on: day)) },
                         nightStart: next.day.nights.map(\.start).min().map { minutes($0, on: day) })
        }
    }

    // MARK: The names

    func testEveryRhythmScenarioIsALaunchName() {
        XCTAssertEqual(SeedScenario.rhythmScenarios.count, 24)
        XCTAssertTrue(SeedScenario.rhythmScenarios.isDisjoint(with: SeedScenario.dayPlanScenarios))
        for scenario in SeedScenario.rhythmScenarios {
            XCTAssertEqual(SeedScenario(rawValue: scenario.rawValue), scenario)
        }
    }

    /// Four hours of the day: a record is never in the future, one at most runs.
    func testNoRhythmSeedWritesAFutureRecord() throws {
        for scenario in SeedScenario.rhythmScenarios {
            for hour in [0, 7, 12, 23] {
                let seeded = try seeded(scenario, at: String(format: "2026-11-30T%02d:35:00", hour))
                XCTAssertLessThanOrEqual(seeded.baby.createdAt, seeded.now, "\(scenario) @ \(hour)")
                for piece in seeded.pieces {
                    XCTAssertLessThanOrEqual(piece.start, seeded.now, "\(scenario) @ \(hour)")
                    XCTAssertLessThanOrEqual(piece.end ?? seeded.now, seeded.now, "\(scenario) @ \(hour)")
                    XCTAssertLessThanOrEqual(piece.start, piece.end ?? seeded.now, "\(scenario) @ \(hour)")
                }
                XCTAssertLessThanOrEqual(seeded.pieces.filter(\.isRunning).count, 1, "\(scenario) @ \(hour)")
                stores.removeAll()
            }
        }
    }

    // MARK: History and the fit

    func testTheFittedSeedsHaveExactlyTheirLastFullDays() throws {
        var counts = SeedScenario.fittedDays
        counts[.rhythmDays0] = 0
        for (scenario, full) in counts {
            let seeded = try seeded(scenario)
            XCTAssertEqual(verdicts(seeded, count: 7), Array(repeating: false, count: 7 - full) + Array(repeating: true, count: full),
                           "\(scenario)")
            XCTAssertEqual(SleepHistory.window(seeded.pieces, baby: seeded.terms, now: seeded.now, calendar: calendar).count,
                           full, "\(scenario)")
        }
    }

    /// Naps 20 min longer and windows 15 min shorter than the table's, and a
    /// last window past the cap that keeps the day full.
    func testTheFittedDaysDifferFromTheTable() throws {
        let seeded = try seeded(.rhythmDays7)
        for (index, shape) in shapes(seeded, count: 7).enumerated() {
            let day = date(index - 7, of: seeded)
            let plan = plan(seeded, on: day)
            let cap = try XCTUnwrap(SleepUsualTable.row(month: seeded.terms.month(on: day))).windowCap
            XCTAssertEqual(shape.naps.map { $0.end - $0.start }, plan.naps.map { $0.minutes + 20 }, "date \(index - 7)")
            XCTAssertEqual(shape.naps.first?.start, plan.naps.first.map { $0.start - 15 }, "date \(index - 7)")
            let last = try XCTUnwrap(shape.lastStretch)
            XCTAssertGreaterThan(last, cap, "date \(index - 7)")
            XCTAssertLessThanOrEqual(last, cap + SleepFullDay.overCapMinutes, "date \(index - 7)")
        }
    }

    func testTheSameWeekIsTheTablesPlan() throws {
        let seeded = try seeded(.rhythmDays7Same)
        XCTAssertEqual(verdicts(seeded, count: 7), Array(repeating: true, count: 7))
        for (index, shape) in shapes(seeded, count: 7).enumerated() {
            let plan = plan(seeded, on: date(index - 7, of: seeded))
            XCTAssertEqual(shape.naps.map(\.start), plan.naps.map(\.start))
            XCTAssertEqual(shape.naps.map(\.end), plan.naps.map(\.end))
            XCTAssertEqual(shape.wake, plan.wakeMinutes)
            XCTAssertEqual(shape.nightStart, plan.bedtimeMinutes)
        }
    }

    /// One full-day edge per date: no morning wake, the cap + 90 (full), the cap +
    /// 91, the plan's naps − 1 (full), − 2, a plain day (full), no night start.
    func testTheFullDayEdgesByDate() throws {
        let seeded = try seeded(.fullDayEdges)
        XCTAssertEqual(verdicts(seeded, count: 7), [false, true, false, true, false, true, false])
        let shapes = shapes(seeded, count: 7)
        let cap = try XCTUnwrap(SleepUsualTable.row(month: seeded.terms.month(on: date(-6, of: seeded)))).windowCap
        let planNaps = plan(seeded, on: date(-4, of: seeded)).napCount
        XCTAssertNil(shapes[0].wake)
        XCTAssertEqual(shapes[1].lastStretch, cap + SleepFullDay.overCapMinutes)
        XCTAssertEqual(shapes[2].lastStretch, cap + SleepFullDay.overCapMinutes + 1)
        XCTAssertEqual(shapes[3].naps.count, planNaps - 1)
        XCTAssertEqual(shapes[4].naps.count, planNaps - 2)
        XCTAssertNil(shapes[6].nightStart)
    }

    // MARK: The transition and the shifts

    func testTheNapTransitionSeedsStandInsideAndOutsideTheBand() throws {
        for scenario in [SeedScenario.napTransition, .napTransitionWrongAge] {
            let seeded = try seeded(scenario)
            XCTAssertEqual(verdicts(seeded, count: 7), Array(repeating: true, count: 7), "\(scenario)")
            for (index, shape) in shapes(seeded, count: 7).enumerated() {
                let day = date(index - 7, of: seeded)
                let planNaps = plan(seeded, on: day).napCount
                XCTAssertEqual(shape.naps.count, index >= 2 ? planNaps - 1 : planNaps, "\(scenario) date \(index - 7)")
                let row = try XCTUnwrap(SleepUsualTable.row(month: seeded.terms.month(on: day)))
                if scenario == .napTransition {
                    XCTAssertTrue(row.naps.contains(planNaps - 1), "the lower count is inside the band at \(row.month) months")
                    XCTAssertEqual(row.usualNaps, planNaps - 1, "the lower count is usual at \(row.month) months")
                } else {
                    XCTAssertFalse(row.naps.contains(planNaps - 1), "the lower count is outside the band at \(row.month) months")
                }
            }
        }
    }

    func testTheCapSeedHasTwoNapsAndWindowsOverTheCap() throws {
        let seeded = try seeded(.napTransitionCap)
        XCTAssertEqual(verdicts(seeded, count: 7), Array(repeating: true, count: 7))
        for (index, shape) in shapes(seeded, count: 7).enumerated() {
            let cap = try XCTUnwrap(SleepUsualTable.row(month: seeded.terms.month(on: date(index - 7, of: seeded)))).windowCap
            XCTAssertEqual(shape.naps.count, 2)
            XCTAssertEqual(shape.naps[1].start - shape.naps[0].end, cap + 20)
            XCTAssertEqual(shape.lastStretch, cap + 20)
        }
    }

    func testTheBedtimeShiftSeeds() throws {
        for scenario in [SeedScenario.bedtimeShift, .calmAndHint1] {
            let seeded = try seeded(scenario)
            XCTAssertEqual(verdicts(seeded, count: 7), Array(repeating: true, count: 7), "\(scenario)")
            let starts = shapes(seeded, count: 7).map(\.nightStart)
            XCTAssertEqual(starts, Array(repeating: seeded.terms.bedtimeMinutes.map { $0 + 30 }, count: 7), "\(scenario)")
        }
        let few = try seeded(.bedtimeFewObs)
        let shapes = shapes(few, count: 7)
        XCTAssertEqual(shapes.compactMap(\.nightStart).count, 2, "two nights' starts observed")
        XCTAssertEqual(verdicts(few, count: 7), [false, false, false, false, false, true, false])
    }

    /// Today's naps short: 1.5's early bedtime is due beside the week's shift.
    func testCalmAndHint1HasTodaysShortNaps() throws {
        let seeded = try seeded(.calmAndHint1, at: "2026-11-30T18:00:00")
        let today = try XCTUnwrap(days(seeded, count: 1).last)
        let lengths = try today.day.naps.map { try XCTUnwrap($0.end).timeIntervalSince($0.start) / 60 }
        XCTAssertEqual(lengths, [30, 30])
    }

    func testTheWakeSeeds() throws {
        let spread = try seeded(.wakeSpread)
        XCTAssertEqual(verdicts(spread, count: 7), Array(repeating: true, count: 7))
        let wakes = shapes(spread, count: 7).compactMap(\.wake)
        XCTAssertEqual(wakes, SeedScenario.wakeSpreadOffsets.map { 420 + $0 })
        XCTAssertGreaterThan(wakes.max()! - wakes.min()!, 60)

        let shift = try seeded(.wakeShift)
        XCTAssertEqual(verdicts(shift, count: 7), Array(repeating: true, count: 7))
        XCTAssertEqual(shapes(shift, count: 7).map(\.wake), Array(repeating: 465, count: 7))
    }

    func testTheBedtimeAdviceSeedsHaveLongNights() throws {
        for scenario in [SeedScenario.bedtimeAdvice, .bedtimeAdviceBreaks] {
            let seeded = try seeded(scenario)
            let week = days(seeded, count: 7).dropLast()
            XCTAssertEqual(week.map(\.isFull), Array(repeating: true, count: 7), "\(scenario)")
            for day in week {
                let row = try XCTUnwrap(SleepUsualTable.row(month: day.terms.month))
                let night = try XCTUnwrap(day.day.nights.first)
                XCTAssertGreaterThan(Int(night.end.timeIntervalSince(night.start) / 60), row.night.upperBound + 20, "\(scenario)")
            }
            XCTAssertEqual(week.first?.terms.planNaps, scenario == .bedtimeAdviceBreaks ? 1 : 3, "\(scenario)")
        }
    }

    // MARK: The picture over time

    func testTheScoreReferenceSeeds() throws {
        for (scenario, full) in [(SeedScenario.scoreRef2, 2), (.scoreRef3, 3)] {
            let seeded = try seeded(scenario)
            XCTAssertEqual(verdicts(seeded, count: 14), Array(repeating: false, count: 14 - full) + Array(repeating: true, count: full),
                           "\(scenario)")
        }
    }

    /// Day Rhythm's mixed picture: each band once, the dates not full, and the
    /// chronic note of short nights, read by the engine the screen reads.
    func testTheDayRhythmMixShowsEveryState() throws {
        typealias Runs = SeedScenario.DayRhythmMix
        let store = try SeededStore(.dayRhythmMix, at: noon)
        stores.append(store)
        let first = calendar.date(byAdding: .day, value: Runs.first, to: calendar.startOfDay(for: store.now))!
        let reading = DayRhythm.read(in: store.context, baby: store.baby, from: first, through: store.now,
                                     now: store.now, calendar: calendar)
        let byDay = Dictionary(uniqueKeysWithValues: reading.dates.enumerated().map { ($0.offset + Runs.first, $0.element.verdict) })
        func band(_ day: Int) -> DayRhythm.Band? {
            if case .figure(let figure) = byDay[day] { return figure.band }
            return nil
        }
        XCTAssertEqual(band(Runs.littleDifferent), .littleDifferent)
        XCTAssertEqual(band(Runs.noticeablyDifferent), .noticeablyDifferent)
        XCTAssertEqual(band(-12), .close)
        for day in [Runs.missingMorning - 1, Runs.missingMorning] {
            XCTAssertEqual(byDay[day], .notFull, "\(day)")
        }
        XCTAssertEqual(byDay[Runs.first], .tooFewReferenceDays)
        XCTAssertEqual(reading.chronic?.keyStem, "night_short")
        XCTAssertEqual(reading.daysToGo, 0)
        // 2 h 30 min a day at 6 months is inside the usual day-sleep range.
        XCTAssertFalse(reading.patterns.contains { $0.kind == .daySleep })
    }

    /// The week's bedtime 30 minutes late raises the bedtime card; its day
    /// sleep is the table's, inside the range, so no day-sleep card.
    func testTheBedtimeShiftSeedShowsTheBedtimePatternCard() throws {
        let store = try SeededStore(.bedtimeShift, at: noon)
        stores.append(store)
        let today = calendar.startOfDay(for: store.now)
        let reading = DayRhythm.read(in: store.context, baby: store.baby, from: today, through: store.now,
                                     now: store.now, calendar: calendar)
        XCTAssertEqual(reading.patterns.map(\.keyStem), ["bedtime_later"])
    }

    func testTheHundredAndTwentyDaysAndTheirRuns() throws {
        typealias Runs = SeedScenario.History120
        for scenario in [SeedScenario.history120, .history120Preterm] {
            let seeded = try seeded(scenario)
            let all = days(seeded, count: Runs.days).dropLast()
            XCTAssertEqual(all.count, 120)
            let notFull = Set(all.enumerated().filter { !$0.element.isFull }.map { $0.offset - Runs.days })
            XCTAssertEqual(notFull, Runs.notFull.union(Runs.afterMidnight).union(Set(Runs.referenceGap)), "\(scenario)")

            // The nights asleep under the usual range for the date's age, each one night.
            for day in Runs.shortNights {
                let history = all[all.startIndex + day + Runs.days]
                let row = try XCTUnwrap(SleepUsualTable.row(month: history.terms.month))
                XCTAssertEqual(history.day.nights.count, 1, "\(scenario) \(day)")
                let night = try XCTUnwrap(history.day.nights.first)
                XCTAssertLessThan(Int(night.asleep / 60), row.night.lowerBound, "\(scenario) \(day)")
            }
            // The nights begun after midnight are filed on the next date and start at 00:20.
            for day in Runs.afterMidnight {
                let next = all[all.startIndex + day + 1 + Runs.days]
                let start = try XCTUnwrap(next.day.nights.first?.start)
                XCTAssertEqual(minutes(start, on: next.day.date), Runs.afterMidnightStart, "\(scenario) \(day)")
            }

            // The score's reference days: the full days of the last 14.
            func references(_ day: Int, countsItself: Bool) -> Int {
                let end = day + Runs.days + (countsItself ? 1 : 0)
                return all[(all.startIndex + end - 14) ..< (all.startIndex + end)].filter(\.isFull).count
            }
            let after = Runs.referenceGap.upperBound
            XCTAssertEqual((after ... after + 2).map { references($0, countsItself: true) }, [0, 1, 2], "\(scenario)")
            XCTAssertEqual((after + 1 ... after + 3).map { references($0, countsItself: false) }, [0, 1, 2], "\(scenario)")
            let before = Runs.referenceGap.lowerBound - 1
            XCTAssertGreaterThanOrEqual(references(before, countsItself: false), 3, "\(scenario)")
            XCTAssertEqual(SleepHistory.window(seeded.pieces, baby: seeded.terms, now: seeded.now, calendar: calendar).count, 7)
        }
    }

    func testTheHundredAndTwentyDaysAreTheSameOnEveryRun() throws {
        let one = try seeded(.history120).pieces.map { [$0.start, $0.end] }
        let two = try seeded(.history120).pieces.map { [$0.start, $0.end] }
        XCTAssertEqual(one, two)
        XCTAssertGreaterThan(one.count, 300)
    }

    func testThePretermSeedIsReadByItsCorrectedAge() throws {
        let seeded = try seeded(.history120Preterm)
        XCTAssertEqual(seeded.baby.gestationalWeeks, 32)
        XCTAssertLessThan(seeded.terms.month(on: seeded.now), try self.seeded(.history120).terms.month(on: seeded.now))
    }

    func testTheEmptyBabyHasNoRecordsAndItsAgeInDays() throws {
        let seeded = try seeded(.emptyBaby)
        XCTAssertTrue(seeded.pieces.isEmpty)
        XCTAssertEqual(calendar.dateComponents([.day], from: seeded.baby.birthDate, to: date(0, of: seeded)).day, 180)
    }

    // MARK: The levers

    func testTheSeedLeversParse() {
        XCTAssertEqual(SeedLevers.parse(nil, default: 30, in: -120 ... 120), 30)
        XCTAssertEqual(SeedLevers.parse("19", default: 30, in: -120 ... 120), 19)
        XCTAssertEqual(SeedLevers.parse("-45", default: 30, in: -120 ... 120), -45)
        XCTAssertNil(SeedLevers.parse("20m", default: 30, in: -120 ... 120))
        XCTAssertNil(SeedLevers.parse("121", default: 30, in: -120 ... 120))
    }

    func testTheShiftLeverMovesTheSeed() throws {
        let suite = "seed-levers-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(SeedLevers.shiftMinutes(default: 30, defaults: defaults), 30)
        defaults.set("20", forKey: "BBShiftMinutes")
        XCTAssertEqual(SeedLevers.shiftMinutes(default: 30, defaults: defaults), 20)
    }

    /// Entitled, free and lapsing: the lapse lever wins while it is set, then
    /// the forced state, then StoreKit's answer.
    func testThePremiumAnswerOfTheLevers() {
        for entitled in [false, true] {
            XCTAssertEqual(SubscriptionManager.premium(entitled: entitled, force: nil, lapsed: nil), entitled)
            XCTAssertTrue(SubscriptionManager.premium(entitled: entitled, force: true, lapsed: nil))
            XCTAssertFalse(SubscriptionManager.premium(entitled: entitled, force: false, lapsed: nil))
            XCTAssertTrue(SubscriptionManager.premium(entitled: entitled, force: nil, lapsed: false))
            XCTAssertFalse(SubscriptionManager.premium(entitled: entitled, force: nil, lapsed: true))
        }
    }

    func testATickingPinRunsFromTheLaunch() {
        let pin = Date(timeIntervalSince1970: 1_000_000)
        let launch = Date(timeIntervalSince1970: 5_000_000)
        XCTAssertEqual(AppClock.pinned(pin: pin, tickFrom: nil, now: launch.addingTimeInterval(90)), pin)
        XCTAssertEqual(AppClock.pinned(pin: pin, tickFrom: launch, now: launch.addingTimeInterval(90)), pin.addingTimeInterval(90))
        XCTAssertEqual(AppClock.pinned(pin: pin, tickFrom: launch, now: launch.addingTimeInterval(-5)), pin, "never back")
    }

    func testTheFitLeverStandsInForTheStoredSwitch() {
        XCTAssertTrue(SleepPlanDeviceSettings.fitsPlan(stored: nil, launch: nil))
        XCTAssertFalse(SleepPlanDeviceSettings.fitsPlan(stored: false, launch: nil))
        XCTAssertTrue(SleepPlanDeviceSettings.fitsPlan(stored: false, launch: true))
        XCTAssertFalse(SleepPlanDeviceSettings.fitsPlan(stored: true, launch: false))
    }

    /// A widget timeline is one fetch spread over minutes: under a ticking
    /// pin each entry stands on its own minute, under a still pin on the pin.
    func testAWidgetEntryMovesWithATickingPin() {
        let fetch = Date(timeIntervalSince1970: 5_000_000)
        let pin = Date(timeIntervalSince1970: 1_000_000)
        let entry = BabyBloomEntry(date: fetch, babyName: "Mia", lastFeedingTime: nil, sleepStartTime: nil,
                                   lastSleepDuration: nil, todayFeedingCount: 0, isAsleep: false,
                                   nextFeedingTime: nil, pinnedNow: pin, pinTicks: true)
        XCTAssertEqual(entry.at(fetch.addingTimeInterval(300)).now, pin.addingTimeInterval(300))
        var still = entry
        still.pinTicks = false
        XCTAssertEqual(still.at(fetch.addingTimeInterval(300)).now, pin)
    }

    func testALaunchWithoutAPinClearsBothClockCopies() throws {
        let suite = "clock-tick-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(12.0, forKey: AppClock.tickMirrorKey)
        AppClock.mirrorPin(into: defaults)
        // The test host launches unpinned: both copies are cleared.
        XCTAssertNil(defaults.object(forKey: AppClock.tickMirrorKey))
        XCTAssertNil(defaults.object(forKey: AppClock.mirrorKey))
    }
}
#endif
