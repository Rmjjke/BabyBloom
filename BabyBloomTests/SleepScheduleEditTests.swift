import SwiftData
import XCTest
@testable import BabyBloom

/// Changing the schedule: what a picker offers, what is saved at once and
/// what is held, the fix, the nap count, and the plan on screen.
final class SleepScheduleEditTests: XCTestCase {

    private typealias Edit = SleepScheduleEdit

    private func edit(_ month: Int, wake: Int? = nil, bedtime: Int? = nil, naps: Int? = nil) -> Edit {
        Edit(saved: .init(wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps), ageMonths: month)
    }

    private func assertInsideTheLimits(_ schedule: SleepSchedule, _ message: @autoclosure () -> String,
                                       line: UInt = #line) {
        XCTAssertTrue(SleepScheduleLimits.contains(wakeMinutes: schedule.wakeMinutes,
                                                   bedtimeMinutes: schedule.bedtimeMinutes),
                      "\(message()): \(schedule.wakeMinutes)–\(schedule.bedtimeMinutes)", line: line)
    }

    // MARK: The pickers' ranges

    func testADefaultDoesNotLimitTheOtherPicker() {
        for month in 0...48 {
            XCTAssertEqual(edit(month).shown.choices(for: .wake), 300...570, "\(month) months")
            XCTAssertEqual(edit(month).shown.choices(for: .bedtime), 900...1410, "\(month) months")
            XCTAssertEqual(edit(month, wake: 300).shown.choices(for: .wake), 300...570, "\(month) months")
            XCTAssertEqual(edit(month, bedtime: 1020).shown.choices(for: .bedtime), 900...1410, "\(month) months")
        }
    }

    func testASetTimeLimitsTheOtherPicker() {
        XCTAssertEqual(edit(6, wake: 420).shown.choices(for: .bedtime), 1020...1410)
        XCTAssertEqual(edit(6, wake: 300).shown.choices(for: .bedtime), 900...1320)
        XCTAssertEqual(edit(6, wake: 570).shown.choices(for: .bedtime), 1170...1410)
        XCTAssertEqual(edit(6, bedtime: 1020).shown.choices(for: .wake), 300...420)
        XCTAssertEqual(edit(6, bedtime: 1410).shown.choices(for: .wake), 390...570)
        let both = edit(6, wake: 420, bedtime: 1200).shown
        XCTAssertEqual(both.choices(for: .wake), 300...570)
        XCTAssertEqual(both.choices(for: .bedtime), 1020...1410)
    }

    /// A picker whose range leaves out its own time draws another one.
    func testAPickerAlwaysOffersTheTimeItShows() {
        let outside = edit(36, wake: 570, bedtime: 1110).shown
        XCTAssertTrue(outside.choices(for: .wake).contains(570))
        XCTAssertEqual(outside.choices(for: .bedtime), 1110...1410)
        let impossible = edit(6, wake: 1000, bedtime: 1430).shown
        XCTAssertTrue(impossible.choices(for: .wake).contains(1000))
        XCTAssertTrue(impossible.choices(for: .bedtime).contains(1430))
    }

    /// Every pair two picks can give, in either order, is inside the limits,
    /// and so is everything saved.
    func testNoTwoPicksLeaveTheLimits() {
        for month in 0...37 {
            for wake in stride(from: 300, through: 570, by: 30) {
                for bedtime in stride(from: 900, through: 1410, by: 30) {
                    for order in [[Edit.Time.wake, .bedtime], [.bedtime, .wake]] {
                        var edit = edit(month)
                        for time in order {
                            edit.set(time, to: time == .wake ? wake : bedtime)
                            assertInsideTheLimits(edit.shown, "\(month) months, \(wake), \(bedtime), \(order)")
                            var saved = edit
                            saved.held = [:]
                            assertInsideTheLimits(saved.shown, "saved, \(month) months, \(wake), \(bedtime)")
                        }
                    }
                }
            }
        }
    }

    /// The order of two picks that go together does not matter.
    func testAPairInsideTheLimitsCanBePickedInEitherOrder() {
        for (month, wake, bedtime) in [(0, 300, 1320), (36, 420, 1020), (6, 300, 900), (6, 570, 1410)] {
            for order in [[Edit.Time.wake, .bedtime], [.bedtime, .wake]] {
                var edit = edit(month)
                for time in order { edit.set(time, to: time == .wake ? wake : bedtime) }
                XCTAssertEqual([edit.shown.wakeMinutes, edit.shown.bedtimeMinutes], [wake, bedtime],
                               "\(month) months, \(order)")
            }
        }
    }

    // MARK: Saved or held

    func testATimeThatFitsIsSavedAloneAndAtOnce() {
        var edit = edit(6)
        edit.set(.wake, to: 405)
        XCTAssertNil(edit.misfit)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 405, bedtimeMinutes: nil, napCount: nil))
        XCTAssertFalse(edit.isHeld)
        XCTAssertFalse(edit.shown.bedtimeIsSet, "the bedtime still moves with the age")
    }

    /// A picker can write back the time it shows.
    func testTheTimeAlreadyShownIsNotAChange() {
        var edit = edit(6)
        let before = edit
        edit.set(.wake, to: edit.shown.wakeMinutes)
        edit.set(.bedtime, to: edit.shown.bedtimeMinutes)
        XCTAssertEqual(edit, before)
    }

    /// At 36 months the day needs 10 h 45 min. A bedtime picker stops 10 h
    /// after the 9:30 wake, at 19:30, so both times wait until the fix.
    func testAPairThatDoesNotFitIsHeldAndTheFixSavesBoth() throws {
        var edit = edit(36)
        edit.set(.wake, to: 570)
        XCTAssertEqual(edit.held, [.wake: 570])
        edit.set(.bedtime, to: 1110)
        XCTAssertEqual(edit.held, [.wake: 570, .bedtime: 1170])
        XCTAssertEqual(edit.saved, .init(), "nothing is saved yet")

        let misfit = try XCTUnwrap(edit.misfit)
        XCTAssertEqual(misfit.direction, .dayTooShort)
        XCTAssertEqual(misfit.neededDayMinutes, 645)
        XCTAssertEqual(misfit.scheduledDayMinutes, 600)
        XCTAssertEqual(misfit.differenceMinutes, 45)
        XCTAssertEqual(misfit.fixBedtimeMinutes, 1215)

        edit.applyFix(bedtime: 1215)
        XCTAssertNil(edit.misfit)
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 570, bedtimeMinutes: 1215, napCount: nil))
    }

    /// 9:30 to 18:30 is outside the limits, so only a stored pair can be it.
    func testAStoredPairThatDoesNotFitShowsTheCheckAndIsFixedInOneTap() throws {
        var edit = edit(36, wake: 570, bedtime: 1110)
        let misfit = try XCTUnwrap(edit.misfit)
        XCTAssertEqual([misfit.neededDayMinutes, misfit.scheduledDayMinutes, misfit.differenceMinutes],
                       [645, 540, 105])
        XCTAssertFalse(edit.isHeld, "these are the saved times")
        edit.applyFix(bedtime: try XCTUnwrap(misfit.fixBedtimeMinutes))
        XCTAssertNil(edit.misfit)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 570, bedtimeMinutes: 1215, napCount: nil))
    }

    /// Where the fix names a bedtime, one tap makes the schedule fit and
    /// saves it at exactly that bedtime. An early bedtime has moved a default
    /// wake, which goes back as the bedtime gets later.
    func testOneTapOfTheFixAlwaysFits() {
        var checked = 0, movedWake = 0
        for month in 0...SleepUsualTable.lastMonth {
            let wakes: [Int?] = [nil] + stride(from: 300, through: 570, by: 30).map(Optional.some)
            for wake in wakes {
                for bedtime in stride(from: 900, through: 1410, by: 15) {
                    var edit = edit(month, wake: wake)
                    edit.set(.bedtime, to: bedtime)
                    guard let fix = edit.misfit?.fixBedtimeMinutes else { continue }
                    checked += 1
                    if wake == nil, edit.shown.wakeMinutes != edit.row?.defaultWake { movedWake += 1 }
                    edit.applyFix(bedtime: fix)
                    XCTAssertNil(edit.misfit, "\(month) months, \(String(describing: wake)), \(bedtime)")
                    XCTAssertFalse(edit.isHeld)
                    XCTAssertEqual(edit.saved.bedtimeMinutes, fix)
                    XCTAssertEqual(edit.saved.wakeMinutes, wake, "the fix changes the bedtime only")
                    assertInsideTheLimits(edit.shown, "\(month) months, the fix \(fix)")
                }
            }
        }
        XCTAssertGreaterThan(checked, 0)
        XCTAssertGreaterThan(movedWake, 0, "the sweep has the moved default wake")
    }

    /// The button names the time, so it is kept even where it is the default;
    /// a picker put back on the default is not a choice.
    func testAFixThatNamesTheDefaultMakesItTheParents() {
        var fixed = edit(24, wake: 570)
        XCTAssertEqual(fixed.shown.bedtimeMinutes, 1185)
        fixed.set(.bedtime, to: 1170)
        XCTAssertEqual(fixed.misfit?.fixBedtimeMinutes, 1185)
        var putBack = fixed
        fixed.applyFix(bedtime: 1185)
        XCTAssertFalse(fixed.isHeld)
        XCTAssertEqual(fixed.saved, .init(wakeMinutes: 570, bedtimeMinutes: 1185, napCount: nil))
        putBack.set(.bedtime, to: 1185)
        XCTAssertFalse(putBack.isHeld)
        XCTAssertEqual(putBack.saved, .init(wakeMinutes: 570, bedtimeMinutes: nil, napCount: nil))
    }

    /// The age can change between drawing the button and the tap. The time
    /// it named is the one on screen then; it is saved if it fits the new age
    /// and held if not.
    func testTheFixKeepsItsNamedTimeWhenTheAgeChanged() {
        var saved = 0, held = 0, otherFix = 0
        for month in 0...SleepUsualTable.lastMonth {
            let wakes: [Int?] = [nil] + stride(from: 300, through: 570, by: 30).map(Optional.some)
            for wake in wakes {
                for bedtime in stride(from: 900, through: 1410, by: 15) {
                    var edit = edit(month, wake: wake)
                    edit.set(.bedtime, to: bedtime)
                    guard let named = edit.misfit?.fixBedtimeMinutes else { continue }
                    edit.ageMonths = month + 1
                    if edit.misfit?.fixBedtimeMinutes != named { otherFix += 1 }
                    let before = edit.saved
                    edit.applyFix(bedtime: named)
                    let message = "\(month) months, \(String(describing: wake)), \(bedtime), the fix \(named)"
                    XCTAssertEqual(edit.shown.bedtimeMinutes, named, message)
                    assertInsideTheLimits(edit.shown, message)
                    if edit.misfit == nil {
                        saved += 1
                        XCTAssertFalse(edit.isHeld, message)
                        XCTAssertEqual(edit.saved.bedtimeMinutes, named, message)
                    } else {
                        held += 1
                        XCTAssertEqual(edit.saved, before, message)
                    }
                }
            }
        }
        XCTAssertGreaterThan(saved, 0)
        XCTAssertGreaterThan(held, 0)
        XCTAssertGreaterThan(otherFix, 0, "the sweep has ages whose own fix is another time")
    }

    func testAHeldTimeSetBackToTheSavedOneIsNoLongerHeld() {
        var edit = edit(36, wake: 435, bedtime: 1200)
        XCTAssertNil(edit.misfit)
        edit.set(.bedtime, to: 1035)
        XCTAssertEqual(edit.held, [.bedtime: 1035])
        XCTAssertEqual(edit.saved.bedtimeMinutes, 1200)
        edit.set(.bedtime, to: 1200)
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 435, bedtimeMinutes: 1200, napCount: nil))
    }

    /// The default is not the parent's own after a change there and back.
    func testAHeldTimeSetBackToTheDefaultStaysADefault() {
        var edit = edit(36)
        XCTAssertEqual(edit.shown.wakeMinutes, 435)
        edit.set(.wake, to: 570)
        XCTAssertEqual(edit.held, [.wake: 570])
        edit.set(.wake, to: 435)
        XCTAssertFalse(edit.isHeld)
        XCTAssertFalse(edit.shown.wakeIsSet)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: nil, bedtimeMinutes: nil, napCount: nil))
    }

    /// The same beside a held bedtime, where the default wake has moved.
    func testAHeldWakeSetBackToTheMovedDefaultStaysADefault() {
        var edit = edit(36)
        edit.set(.bedtime, to: 1000)
        XCTAssertEqual(edit.shown.wakeMinutes, 400)
        edit.set(.wake, to: 390)
        XCTAssertEqual(edit.held, [.wake: 390, .bedtime: 1000])
        edit.set(.wake, to: 400)
        XCTAssertEqual(edit.held, [.bedtime: 1000])
        XCTAssertFalse(edit.shown.wakeIsSet)
    }

    func testHeldTimesGiveWayToANewerStoredSchedule() {
        let stored = Edit.Saved(wakeMinutes: 420, bedtimeMinutes: 1200)
        let held = Edit.Held(times: [.wake: 570], over: stored)
        XCTAssertEqual(held.times(over: stored), [.wake: 570])
        for newer in [Edit.Saved(wakeMinutes: 420, bedtimeMinutes: 1335), Edit.Saved(wakeMinutes: 420),
                      Edit.Saved(wakeMinutes: 420, bedtimeMinutes: 1200, napCount: 2)] {
            XCTAssertEqual(held.times(over: newer), [:])
        }
        XCTAssertEqual(Edit.Held().times(over: stored), [:])
    }

    /// A new age can make the held times fit.
    func testHeldTimesAreSavedOnceANewAgeFitsThem() {
        var edit = edit(36)
        edit.set(.wake, to: 570)
        edit.set(.bedtime, to: 1170)
        XCTAssertTrue(edit.isHeld)
        edit.settle()
        XCTAssertTrue(edit.isHeld, "still 36 months")
        edit.ageMonths = 12
        XCTAssertNil(edit.misfit)
        edit.settle()
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 570, bedtimeMinutes: 1170, napCount: nil))
    }

    // MARK: Naps

    func testNoNapsSavesTheHeldTimesAndHoldsNothing() {
        var edit = edit(36, naps: 1)
        edit.set(.wake, to: 570)
        edit.set(.bedtime, to: 1170)
        XCTAssertTrue(edit.isHeld)
        edit.decreaseNaps()
        XCTAssertNil(edit.misfit)
        XCTAssertEqual(edit.saved, .init(wakeMinutes: 570, bedtimeMinutes: 1170, napCount: 0))
        XCTAssertFalse(edit.isHeld)
        edit.set(.bedtime, to: 1180)
        XCTAssertEqual(edit.saved.bedtimeMinutes, 1180)

        edit.backToAuto()
        XCTAssertNotNil(edit.misfit, "the check is back, on the saved times")
        XCTAssertFalse(edit.isHeld)
    }

    func testTheCountIsSavedWhileTheTimesAreHeld() {
        var edit = edit(36)
        edit.set(.wake, to: 570)
        edit.set(.bedtime, to: 1170)
        edit.increaseNaps()
        XCTAssertTrue(edit.isHeld)
        XCTAssertNil(edit.saved.wakeMinutes)
        XCTAssertNotNil(edit.saved.napCount)
    }

    func testTheStepperStartsFromAutosNumberAndGoesBackToAuto() {
        var edit = edit(6)
        let auto = edit.napCount
        XCTAssertTrue(edit.isAutoNaps)
        edit.increaseNaps()
        XCTAssertEqual(edit.saved.napCount, auto + 1)
        XCTAssertFalse(edit.isAutoNaps)
        edit.decreaseNaps()
        XCTAssertEqual(edit.saved.napCount, auto, "Auto's own number is still set by hand")
        XCTAssertFalse(edit.isAutoNaps)
        edit.backToAuto()
        XCTAssertNil(edit.saved.napCount)
        XCTAssertEqual(edit.napCount, auto)
    }

    func testTheStepperStopsAtTheEndsOfItsRange() throws {
        for month in 0...SleepUsualTable.lastMonth {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            let lowest = month < 12 ? 1 : 0
            var edit = edit(month)
            for _ in 0..<20 { edit.decreaseNaps() }
            XCTAssertEqual(edit.napCount, lowest, "\(month) months")
            XCTAssertFalse(edit.canDecreaseNaps)
            for _ in 0..<20 { edit.increaseNaps() }
            XCTAssertEqual(edit.napCount, row.naps.upperBound + 2, "\(month) months")
            XCTAssertFalse(edit.canIncreaseNaps)
            XCTAssertTrue(edit.canDecreaseNaps)
        }
    }

    func testAStoredCountPastTheRangeOnlyGoesDown() throws {
        let top = try XCTUnwrap(SleepUsualTable.row(month: 24)).naps.upperBound + 2
        var edit = edit(24, naps: top + 2)
        XCTAssertEqual(edit.napCount, top + 2, "shown as it is")
        XCTAssertFalse(edit.canIncreaseNaps)
        edit.increaseNaps()
        XCTAssertEqual(edit.napCount, top + 2)
        edit.decreaseNaps()
        XCTAssertEqual(edit.napCount, top + 1)
    }

    func testAutoNeverPicksNoNaps() {
        for month in 0...SleepUsualTable.lastMonth {
            for wake in stride(from: 300, through: 570, by: 30) {
                for bedtime in stride(from: 900, through: 1410, by: 30)
                where SleepScheduleLimits.contains(wakeMinutes: wake, bedtimeMinutes: bedtime) {
                    XCTAssertGreaterThanOrEqual(edit(month, wake: wake, bedtime: bedtime).napCount, 1,
                                                "\(month) months, \(wake), \(bedtime)")
                }
            }
        }
    }

    func testAStoredZeroReadsAsAutoUnderTwelveMonths() {
        let under = edit(11, naps: 0)
        XCTAssertTrue(under.isAutoNaps)
        XCTAssertGreaterThanOrEqual(under.napCount, 1)
        XCTAssertFalse(under.plan.isNightOnly)
        let from = edit(12, naps: 0)
        XCTAssertFalse(from.isAutoNaps)
        XCTAssertEqual(from.napCount, 0)
        XCTAssertTrue(from.plan.isNightOnly)
        XCTAssertNil(from.napNote)
    }

    /// Only about a number set by hand; one that cannot fit the times first.
    func testTheNapNote() throws {
        var seen: Set<String> = []
        for month in 0...SleepUsualTable.lastMonth {
            let row = try XCTUnwrap(SleepUsualTable.row(month: month))
            XCTAssertNil(edit(month).napNote, "Auto, \(month) months")
            for count in 1...(row.naps.upperBound + 2) {
                let edit = edit(month, naps: count)
                switch edit.napNote {
                case .doesNotFit:
                    XCTAssertFalse(edit.plan.napCountFits)
                    seen.insert("fit")
                case .usual(let range):
                    XCTAssertEqual(range, row.naps)
                    XCTAssertFalse(range.contains(count))
                    XCTAssertTrue(edit.plan.napCountFits)
                    seen.insert("usual")
                case nil:
                    XCTAssertTrue(row.naps.contains(count) && edit.plan.napCountFits)
                }
            }
        }
        XCTAssertEqual(seen, ["fit", "usual"])
    }

    func testPastTheTableThereAreNoNapsAndNoCheck() {
        var edit = edit(SleepUsualTable.lastMonth + 1)
        XCTAssertNil(edit.row)
        XCTAssertNil(edit.napChoices)
        XCTAssertFalse(edit.canDecreaseNaps || edit.canIncreaseNaps)
        XCTAssertTrue(edit.plan.isNightOnly)
        edit.set(.wake, to: 570)
        XCTAssertNil(edit.misfit)
        XCTAssertEqual(edit.saved.wakeMinutes, 570)
    }

    // MARK: The preview

    /// On a day with nothing logged, the preview is the plan Home reads.
    @MainActor
    func testThePreviewIsThePlanHomeReads() throws {
        let values: [(wake: Int?, bedtime: Int?, naps: Int?)] = [
            (nil, nil, nil), (405, nil, nil), (nil, 1170, 2), (420, 1215, 3), (300, nil, 0), (420, 1380, nil),
        ]
        // The last one was born early, so its corrected age is younger.
        for (days, weeks) in [(20, nil), (190, nil), (400, nil), (800, nil), (1300, nil), (200, 30)] as [(Int, Int?)] {
            for value in values {
                let (context, baby) = try store(bornDaysBefore: days, gestationalWeeks: weeks)
                baby.sleepWakeMinutes = value.wake
                baby.sleepBedtimeMinutes = value.bedtime
                baby.sleepNapCountManual = value.naps
                try context.save()

                let month = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate, gestationalWeeks: weeks,
                                                               now: Self.pinned)
                let edit = Edit(saved: .init(baby), ageMonths: month)
                let reading = try XCTUnwrap(SleepPlanReading(in: context, now: Self.pinned, calendar: Self.calendar))
                XCTAssertEqual(edit.plan, reading.plan.base, "\(month) months, \(value)")
                XCTAssertEqual(edit.row, reading.row)
                XCTAssertEqual(edit.misfit, SleepScheduleFit.check(row: reading.row, schedule: reading.schedule))
            }
        }
    }

    /// The row and the schedule are of the age at the moment read, whatever
    /// the age is today: a stored 0 is Auto before 12 months, "No naps" after.
    func testAReadingTakesOneAgeFromItsOwnMoment() throws {
        let (context, baby) = try store(bornDaysBefore: 0)
        baby.sleepNapCountManual = 0
        try context.save()
        let birthday = try XCTUnwrap(Self.calendar.date(byAdding: .month, value: 12, to: baby.birthDate))
        func reading(_ days: Int) throws -> SleepPlanReading {
            let moment = try XCTUnwrap(Self.calendar.date(byAdding: .day, value: days, to: birthday))
            return try XCTUnwrap(SleepPlanReading(in: context, now: moment, calendar: Self.calendar))
        }
        let before = try reading(-2)
        XCTAssertEqual(before.row?.month, 11)
        XCTAssertNil(before.schedule.napCount)
        let after = try reading(2)
        XCTAssertEqual(after.row?.month, 12)
        XCTAssertEqual(after.schedule.napCount, 0)
    }

    /// A 45-minute waking after the morning edge is inside the night at 36
    /// months and ends it at 0.
    func testAReadingJoinsTheNightAtItsOwnAge() throws {
        let (context, baby) = try store(bornDaysBefore: 20)
        baby.sleepWakeMinutes = 480
        let midnight = Self.calendar.startOfDay(for: Self.pinned)
        for (start, end) in [(-90, 390), (435, 540)] {
            let entry = SleepEntry(startTime: midnight.addingTimeInterval(Double(start * 60)), type: .night)
            entry.endTime = midnight.addingTimeInterval(Double(end * 60))
            entry.baby = baby
            context.insert(entry)
        }
        try context.save()

        let reading = try XCTUnwrap(SleepPlanReading(in: context, now: Self.pinned, calendar: Self.calendar))
        let pieces = try context.fetch(FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)]))
            .map(SleepPiece.init)
        func today(_ month: Int) -> SleepToday {
            SleepToday.read(pieces: pieces, earliest: pieces.first,
                            rule: SleepJoinRule(schedule: reading.schedule, correctedAgeMonths: month),
                            expectedNaps: reading.plan.base.napCount, now: Self.pinned, calendar: Self.calendar)
        }
        XCTAssertEqual(reading.today.facts, today(0).facts)
        XCTAssertNotEqual(reading.today.facts, today(36).facts)
    }

    /// Far from the real date, so a reader that takes its age from the real
    /// clock gives another plan.
    private static let pinned = calendar.date(from: DateComponents(year: 2024, month: 5, day: 15, hour: 10))!

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func store(bornDaysBefore days: Int, gestationalWeeks: Int? = nil) throws -> (ModelContext, Baby) {
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        let context = ModelContext(container)
        let birth = try XCTUnwrap(Self.calendar.date(byAdding: .day, value: -days, to: Self.pinned))
        let baby = Baby(name: "Mia", birthDate: birth, gender: .female, feedingType: .breast)
        baby.gestationalWeeks = gestationalWeeks
        context.insert(baby)
        return (context, baby)
    }

    // MARK: Hidden hints

    /// Each kind has its own name in the list, and a stored one this version
    /// does not know is not listed or counted.
    @MainActor
    func testTheHiddenListNamesEveryKindOnce() {
        let names = SleepHint.Kind.allCases.map(\.nameKey)
        XCTAssertEqual(Set(names).count, names.count)
        let all = HiddenHintsView.listed(premium: true)
        XCTAssertEqual(all, SleepHint.Kind.allCases)
        for name in all.map(\.nameKey) { XCTAssertNotEqual(name.l, name, "no text for \(name)") }
        XCTAssertEqual(HiddenHintsView.kinds(Set(SleepHint.Kind.allCases.map(\.rawValue)).union(["later"]),
                                             premium: true), all)
        XCTAssertEqual(HiddenHintsView.kinds([all[3].rawValue, all[1].rawValue], premium: true), [all[1], all[3]])
    }

    /// The week's four kinds are Premium's: listed after the eight of the day
    /// for it, and without it kept stored but neither listed nor counted.
    @MainActor
    func testTheWeeksKindsAreListedOnlyForPremium() {
        let free = HiddenHintsView.listed(premium: false)
        let premium = HiddenHintsView.listed(premium: true)
        XCTAssertEqual(free, SleepHint.Kind.allCases.filter { !$0.isOfTheWeek })
        XCTAssertEqual(free.count, 8)
        XCTAssertEqual(Array(premium.prefix(8)), free)
        XCTAssertEqual(premium.suffix(4), [.fewerNaps, .weekBedtime, .weekWake, .bedtimeAdvice])
        let hidden: Set<String> = [SleepHint.Kind.weekWake.rawValue, SleepHint.Kind.shortNap.rawValue]
        XCTAssertEqual(HiddenHintsView.kinds(hidden, premium: false), [.shortNap])
        XCTAssertEqual(HiddenHintsView.kinds(hidden, premium: true), [.shortNap, .weekWake])
    }
}
