import SwiftData
import SwiftUI
import XCTest
@testable import BabyBloom

/// Saving, deleting and bringing back a sleep record in the store.
@MainActor
final class SleepRecordActionsTests: XCTestCase {

    private var afterChangeCalls = 0
    private var savedAfterChange: (@MainActor () -> Void)!
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_040)

    override func setUp() async throws {
        afterChangeCalls = 0
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = { [unowned self] in self.afterChangeCalls += 1 }
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
    }

    private func makeContext() throws -> ModelContext {
        let schema = AppSchema.schema
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        let context = ModelContext(container)
        // Six months old at `now`.
        context.insert(Baby(name: "Mia", birthDate: now.addingTimeInterval(-183 * 86_400),
                            gender: .female, feedingType: .breast))
        try context.save()
        return context
    }

    private func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    private func draft(_ from: Double, _ to: Double?, id: UUID? = nil,
                       type: SleepEntry.SleepType = .nap) -> SleepRecordDraft {
        SleepRecordDraft(id: id, start: ago(from), end: to.map { .at(ago($0)) } ?? .open, type: type)
    }

    @discardableResult
    private func save(_ draft: SleepRecordDraft, location: SleepEntry.SleepLocation? = .crib,
                      confirmed: Bool = false, in context: ModelContext) -> SleepRecordProblem? {
        TimerActions.save(draft, location: location, lengthConfirmed: confirmed, now: now, in: context)
    }

    private func sleeps(_ context: ModelContext) throws -> [SleepEntry] {
        try context.fetch(FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)]))
    }

    // MARK: Save

    func testASaveStoresTheRecordWithItsBabyAndReconciles() throws {
        let context = try makeContext()
        XCTAssertNil(save(draft(120, 60), location: .arms, in: context))
        let entry = try XCTUnwrap(sleeps(context).first)
        XCTAssertEqual(entry.startTime, ago(120))
        XCTAssertEqual(entry.endTime, ago(60))
        XCTAssertEqual(entry.location, .arms)
        XCTAssertNotNil(entry.baby)
        XCTAssertEqual(afterChangeCalls, 1)
    }

    /// The timer's seconds: the form's 13:20 is stored as the timer's 13:20:40.
    func testASaveJoinsTheSecondsOfTheSleepBeforeIt() throws {
        let context = try makeContext()
        let timed = SleepEntry(startTime: ago(120), type: .nap)
        timed.endTime = ago(60) + 40
        context.insert(timed)
        try context.save()
        XCTAssertNil(save(draft(60, 30), in: context))
        let saved = try XCTUnwrap(sleeps(context).last)
        XCTAssertEqual(saved.startTime, ago(60) + 40)
        XCTAssertEqual(saved.endTime, ago(30))
        XCTAssertNil(save(draft(60, 20, id: saved.id), in: context))
        XCTAssertEqual(saved.startTime, ago(60) + 40, "an edit joins it too, and not with itself")
        XCTAssertEqual(saved.endTime, ago(20))
    }

    func testARefusedSaveWritesNothing() throws {
        let context = try makeContext()
        save(draft(120, 60), in: context)
        let other = try XCTUnwrap(TimerActions.sleepPieces(in: context).first)
        afterChangeCalls = 0
        XCTAssertEqual(save(draft(90, 30), in: context), .overlap(other, .start))
        XCTAssertEqual(save(draft(90, 30), confirmed: true, in: context), .overlap(other, .start),
                       "confirming a length saves over nothing")
        XCTAssertEqual(try sleeps(context).count, 1)
        XCTAssertEqual(afterChangeCalls, 0)
    }

    /// Add Sleep opens with Start = End = now: one tap on Save stored
    /// "Nap, 0 min". A stop in the timer's first minute and a type change of
    /// a record that already has no length are not typed times.
    func testASleepOfNoLengthIsRefusedFromAFormOnly() throws {
        let context = try makeContext()
        XCTAssertEqual(save(draft(0, 0), in: context), .noLength)
        XCTAssertEqual(save(draft(0, 0), confirmed: true, in: context), .noLength, "there is no length to confirm")
        XCTAssertEqual(try sleeps(context).count, 0)
        XCTAssertEqual(SleepRecordMessage(.noLength, now: now),
                       SleepRecordMessage(.length(minutes: 0, .end), now: now))

        XCTAssertNil(save(draft(30, 10), in: context))
        let stored = try XCTUnwrap(try sleeps(context).first)
        XCTAssertEqual(save(draft(30, 30, id: stored.id), in: context), .noLength, "an edit types its times")

        let running = TimerActions.startSleep(.nap, in: context)
        running.startTime = now.addingTimeInterval(-20)
        XCTAssertEqual(TimerActions.stopSleep(id: running.id, at: now, now: now, in: context), .saved)
        XCTAssertNil(TimerActions.setType(.night, ofStopped: running.id, now: now, in: context))
        XCTAssertEqual(try sleeps(context).first { $0.id == running.id }?.type, .night)

        // A wake time the parent picks, in the time sheet or in the question
        // after a stop, is typed: in the minute the sleep began it is refused.
        let other = try makeContext()
        let picked = TimerActions.startSleep(.nap, in: other)
        picked.startTime = now.addingTimeInterval(-40 * 60)
        let begun = picked.startTime
        XCTAssertEqual(TimerActions.stopSleep(id: picked.id, at: begun, picked: true, now: now, in: other),
                       .refused(.noLength))
        XCTAssertEqual(TimerActions.stopSleep(id: picked.id, at: now, now: now, in: other), .saved)
        let answer = SleepRecordDraft(id: picked.id, start: begun, end: .at(begun), type: .nap)
        XCTAssertEqual(TimerActions.save(answer, location: nil, answersStop: true, now: now, in: other), .noLength)
    }

    func testALongSleepIsSavedOnlyOnceConfirmed() throws {
        let context = try makeContext()
        XCTAssertEqual(save(draft(23 * 60, 0), in: context), .length(minutes: 23 * 60, .end))
        XCTAssertEqual(try sleeps(context).count, 0)
        XCTAssertNil(save(draft(23 * 60, 0), confirmed: true, in: context))
        XCTAssertEqual(try sleeps(context).count, 1)
    }

    /// What the Live Activity is built from: a record without an end, with
    /// the start the parent gave.
    func testAStillRunningSaveIsATimerFromItsStart() throws {
        let context = try makeContext()
        XCTAssertNil(save(draft(40, nil, type: .night), location: .stroller, in: context))
        let entry = try XCTUnwrap(sleeps(context).first)
        XCTAssertTrue(entry.isActive)
        XCTAssertEqual(entry.startTime, ago(40))
        XCTAssertEqual(entry.type, .night)
        XCTAssertEqual(entry.location, .stroller)
        XCTAssertEqual(afterChangeCalls, 1)

        let running = SleepPiece(entry)
        XCTAssertEqual(save(draft(30, 10), in: context), .overlap(running, .start))
        XCTAssertEqual(save(draft(30, nil), in: context), .overlap(running, .start), "one timer at a time")
        XCTAssertNil(save(draft(90, 60), in: context), "a sleep from before the timer")
    }

    func testAnEditChangesEveryFieldOfItsOwnRecord() throws {
        let context = try makeContext()
        save(draft(120, 60), location: nil, in: context)
        let entry = try XCTUnwrap(sleeps(context).first)
        entry.notes = "kept"
        let created = entry.createdAt
        XCTAssertNil(save(draft(130, 50, id: entry.id, type: .night), location: .arms, in: context))
        XCTAssertEqual(try sleeps(context).count, 1)
        XCTAssertEqual(entry.startTime, ago(130))
        XCTAssertEqual(entry.endTime, ago(50))
        XCTAssertEqual(entry.type, .night)
        XCTAssertEqual(entry.location, .arms)
        XCTAssertEqual(entry.notes, "kept")
        XCTAssertEqual(entry.createdAt, created)
    }

    func testAnEditOfADeletedRecordBringsNothingBack() throws {
        let context = try makeContext()
        XCTAssertNil(save(draft(120, 60, id: UUID()), in: context))
        XCTAssertEqual(try sleeps(context).count, 0)
    }

    func testOnlyAFinishedSleepOpensAndWithoutAPlaceItKeepsNone() throws {
        let running = SleepEntry(startTime: ago(30), type: .nap)
        XCTAssertNil(SleepRecordEdit(running))
        let backwards = SleepEntry(startTime: ago(30), type: .nap)
        backwards.endTime = ago(50)
        let record = try XCTUnwrap(SleepRecordEdit(backwards))
        XCTAssertEqual(record.end, record.start, "an end stored before the start reads as no sleep")
        XCTAssertNil(record.location)

        let context = try makeContext()
        save(draft(120, 60), location: nil, in: context)
        let entry = try XCTUnwrap(sleeps(context).first)
        XCTAssertNil(save(draft(120, 50, id: entry.id), location: SleepRecordEdit(entry)?.location, in: context))
        XCTAssertNil(entry.location)
    }

    // MARK: Delete and Undo

    func testARecentRecordGoesAtOnceAndUndoBringsItBack() throws {
        let context = try makeContext()
        save(draft(120, 60), location: .arms, in: context)
        let entry = try XCTUnwrap(sleeps(context).first)
        let id = entry.id
        let deleter = SleepRecordDeleter()
        deleter.request(entry, now: now, in: context)
        XCTAssertFalse(deleter.isAsking)
        XCTAssertEqual(try sleeps(context).count, 0)
        XCTAssertEqual(deleter.undoSlot(in: context)?.id, id)

        deleter.undo(in: context)
        let restored = try XCTUnwrap(sleeps(context).first)
        XCTAssertEqual(restored.id, id)
        XCTAssertEqual(restored.endTime, ago(60))
        XCTAssertEqual(restored.location, .arms)
        XCTAssertNotNil(restored.baby)
        XCTAssertEqual(deleter.restoredID, id)
        deleter.forgetRestoredRow()
        XCTAssertNil(deleter.restoredID)
        XCTAssertNil(deleter.undoSlot(in: context))
        XCTAssertNil(TimerActions.restore(SleepRecordSnapshot(restored, among: []), in: context))
        XCTAssertEqual(try sleeps(context).count, 1, "a record that is there is not added again")

        deleter.undo(in: context)
        XCTAssertEqual(try sleeps(context).count, 1, "a second tap adds no second record")
    }

    func testAnOldRecordAsksFirstAndStillLeavesTheLine() throws {
        let context = try makeContext()
        save(draft(400, 301), confirmed: true, in: context)
        let entry = try XCTUnwrap(sleeps(context).first)
        let question = SleepRecordDeleter.Question.delete(SleepPiece(entry))
        let deleter = SleepRecordDeleter()
        deleter.request(entry, now: now, in: context)
        XCTAssertTrue(deleter.isAsking)
        XCTAssertEqual(deleter.question, question)
        XCTAssertEqual(try sleeps(context).count, 1)
        XCTAssertNil(deleter.undoSlot(in: context))

        deleter.confirm(question, in: context)
        XCTAssertEqual(try sleeps(context).count, 0)
        XCTAssertNotNil(deleter.undoSlot(in: context))
        deleter.dropLine()
        XCTAssertNil(deleter.undoSlot(in: context))
    }

    func testARunningSleepIsCancelledWithNoLineAndNotOnceItHasStopped() throws {
        let context = try makeContext()
        save(draft(40, nil), in: context)
        let entry = try XCTUnwrap(sleeps(context).first)
        let question = SleepRecordDeleter.Question.cancelTimer(SleepPiece(entry))
        let deleter = SleepRecordDeleter()
        deleter.request(entry, now: now, in: context)
        XCTAssertEqual(deleter.question, question)
        XCTAssertEqual(try sleeps(context).count, 1)

        // The Lock Screen's stop, with the question up.
        TimerActions.stop(entryID: entry.id, kind: .sleep, at: ago(5), in: context)
        deleter.confirm(question, in: context)
        XCTAssertEqual(try sleeps(context).count, 1, "a finished record is not a timer to cancel")

        entry.endTime = nil
        try context.save()
        deleter.confirm(question, in: context)
        XCTAssertEqual(try sleeps(context).count, 0)
        XCTAssertNil(deleter.undoSlot(in: context))
    }

    func testARefusedUndoKeepsTheRecordDeletedAndTheLineThere() throws {
        let context = try makeContext()
        save(draft(120, 60), in: context)
        let deleter = SleepRecordDeleter()
        deleter.request(try XCTUnwrap(sleeps(context).first), now: now, in: context)
        save(draft(90, nil), in: context)
        let running = try XCTUnwrap(TimerActions.sleepPieces(in: context).first)

        deleter.undo(in: context)
        XCTAssertEqual(deleter.question, .undoRefused(running))
        XCTAssertTrue(deleter.isAsking)
        XCTAssertEqual(try sleeps(context).map(\.id), [running.id])
        XCTAssertNotNil(deleter.undoSlot(in: context))
    }

    func testANewDeleteAndLeavingTheScreenForgetTheRestoredRow() throws {
        for leaves in [true, false] {
            let context = try makeContext()
            save(draft(120, 60), in: context)
            let deleter = SleepRecordDeleter()
            deleter.request(try XCTUnwrap(sleeps(context).first), now: now, in: context)
            deleter.undo(in: context)
            XCTAssertNotNil(deleter.restoredID)
            if leaves {
                deleter.dropLine()
            } else {
                deleter.request(try XCTUnwrap(sleeps(context).first), now: now, in: context)
            }
            XCTAssertNil(deleter.restoredID, "leaves the screen: \(leaves)")
        }
    }

    /// The menu was open while the sleep was stopped, or deleted, elsewhere.
    func testCancelSleepAsksOnlyAboutARunningSleep() throws {
        let context = try makeContext()
        save(draft(40, nil), in: context)
        let entry = try XCTUnwrap(sleeps(context).first)
        let id = entry.id
        let asked = SleepRecordDeleter()
        asked.requestCancel(id, in: context)
        XCTAssertEqual(asked.question, .cancelTimer(SleepPiece(entry)))
        XCTAssertTrue(asked.isAsking)
        XCTAssertEqual(try sleeps(context).count, 1)

        let late = SleepRecordDeleter()
        TimerActions.stop(entryID: id, kind: .sleep, at: ago(5), in: context)
        late.requestCancel(id, in: context)
        XCTAssertEqual(try sleeps(context).count, 1, "a finished record is not deleted from the menu")
        TimerActions.delete(sleeps: [entry], in: context)
        late.requestCancel(id, in: context)
        XCTAssertNil(late.question)
        XCTAssertFalse(late.isAsking)
    }

    /// Beside a cancelled timer, an older record's Undo would seem to be its.
    func testCancellingTheTimerTakesAnOlderLineAway() throws {
        let context = try makeContext()
        save(draft(120, 60), in: context)
        let deleter = SleepRecordDeleter()
        deleter.request(try XCTUnwrap(sleeps(context).first), now: now, in: context)
        save(draft(40, nil), in: context)
        let timer = try XCTUnwrap(sleeps(context).first)
        deleter.request(timer, now: now, in: context)
        XCTAssertNotNil(deleter.undoSlot(in: context), "not before the answer")
        deleter.confirm(.cancelTimer(SleepPiece(timer)), in: context)
        XCTAssertNil(deleter.undoSlot(in: context))
    }

    /// Two records an earlier version stored over each other.
    func testARecordThatAlreadyOverlappedBlocksUndoOnlyOnceItTakesMore() throws {
        for (from, to, isRefused) in [(70.0, 10.0, false), (65.0, 20.0, false), (115.0, 10.0, true)] {
            let context = try makeContext()
            let first = SleepEntry(startTime: ago(120), type: .nap), second = SleepEntry(startTime: ago(70), type: .nap)
            first.endTime = ago(60)
            second.endTime = ago(10)
            context.insert(first)
            context.insert(second)
            try context.save()
            let deleter = SleepRecordDeleter()
            deleter.request(first, now: now, in: context)
            XCTAssertNil(save(draft(from, to, id: second.id), in: context))
            deleter.undo(in: context)
            XCTAssertEqual(try sleeps(context).count, isRefused ? 1 : 2, "\(from)–\(to)")
            XCTAssertEqual(deleter.isAsking, isRefused, "\(from)–\(to)")
        }
    }

    // MARK: The line's place

    private struct Row: Identifiable {
        let id = UUID()
        let date: Date
    }

    /// "row" and "undo" in the list's order.
    private func order(_ rows: [Row], deletedAt date: Date?) -> [String] {
        let undo = date.map {
            BBHistoryUndo(id: UUID(), date: $0,
                          line: BBUndoLine(text: "", undoTitle: "", undoIdentifier: "", onUndo: {}))
        }
        return BBHistorySlot.slots(rows, date: \.date, undo: undo).map {
            if case .undo = $0 { "undo" } else { "row" }
        }
    }

    func testTheLineStandsWhereTheRowWas() {
        let rows = [Row(date: ago(10)), Row(date: ago(30))]
        XCTAssertEqual(order(rows, deletedAt: ago(5)), ["undo", "row", "row"])
        XCTAssertEqual(order(rows, deletedAt: ago(20)), ["row", "undo", "row"])
        XCTAssertEqual(order(rows, deletedAt: ago(40)), ["row", "row", "undo"])
        XCTAssertEqual(order([], deletedAt: ago(40)), ["undo"])
        XCTAssertEqual(order(rows, deletedAt: nil), ["row", "row"])
    }

    /// The list can hold the row and its line at once for a moment.
    func testTheLineAndItsRowAreTwoSlots() {
        let row = Row(date: ago(10))
        let undo = BBHistoryUndo(id: row.id, date: row.date,
                                 line: BBUndoLine(text: "", undoTitle: "", undoIdentifier: "", onUndo: {}))
        let ids = BBHistorySlot.slots([row], date: \.date, undo: undo).map(\.id)
        XCTAssertEqual(Set(ids).count, 2)
    }

    // MARK: The words

    func testAMessageNamesTheOtherSleepAndItsDayWhenItIsNotToday() {
        let today = SleepPiece(start: ago(1), end: now, type: .nap)
        let old = SleepPiece(start: ago(3 * 1440), end: ago(3 * 1440 - 60), type: .night)
        XCTAssertEqual(SleepRecordMessage(.overlap(today, .start), now: now).body,
                       ReportFormat.sentence("sleeprecord.overlap_body_fmt".l,
                                             value: SleepRecordMessage.name(today, dated: false).shown))
        XCTAssertEqual(SleepRecordMessage(.overlap(old, .start), now: now).body,
                       ReportFormat.sentence("sleeprecord.overlap_body_fmt".l,
                                             value: SleepRecordMessage.name(old, dated: true).shown))
        let name = SleepRecordMessage.name(old, dated: true).shown
        for part in [old.type.displayName.l, ReportFormat.dayMonth(old.start),
                     ReportFormat.glued(old.start.appTimeOfDay), ReportFormat.glued(ago(3 * 1440 - 60).appTimeOfDay)] {
            XCTAssertTrue(name.contains(part), "«\(name)» has no «\(part)»")
        }
        XCTAssertEqual(SleepRecordMessage(deleting: today).body, SleepRecordMessage.name(today, dated: true).shown,
                       "a delete always names the day")
        XCTAssertEqual(SleepRecordMessage.name(today, now: now), SleepRecordMessage.name(today, dated: false))
        let spoken = SleepRecordMessage.name(old, now: now).spoken
        for part in [ReportFormat.dayMonth(old.start),
                     SleepPlanText.clockRange(from: old.start, to: ago(3 * 1440 - 60)).spoken] {
            XCTAssertTrue(spoken.contains(part), "«\(spoken)» has no «\(part)»")
        }
    }

    func testARunningSleepHasMessagesOfItsOwn() {
        let running = SleepPiece(start: ago(30), end: nil, type: .nap)
        let start = ReportFormat.glued(running.start.appTimeOfDay)
        XCTAssertEqual(SleepRecordMessage(.overlap(running, .end), now: now).body,
                       ReportFormat.sentence("sleeprecord.overlap_timer_body_fmt".l, value: start))
        XCTAssertEqual(SleepRecordMessage(undoRefusedBy: running, now: now).body,
                       ReportFormat.sentence("sleeprecord.undo_timer_body_fmt".l, value: start))
    }
}

/// The form's two times and their pickers' limits.
final class SleepFormTimesTests: XCTestCase {

    private let madrid = TimeZone(identifier: "Europe/Madrid")!

    private func utc(_ text: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: text))
    }

    func testNoPickerGoesPastNowAndTheEndStartsAtTheStart() throws {
        let start = try utc("2026-11-30T12:00:00Z"), end = try utc("2026-11-30T13:00:00Z")
        let now = try utc("2026-11-30T15:00:00Z")
        let times = SleepFormTimes(start: start, end: end, timeZone: madrid)
        let shownNow = SleepWallTime.shown(now, timeZone: madrid)
        XCTAssertEqual(times.startRange(now: now).upperBound, shownNow)
        XCTAssertEqual(times.endRange(now: now), times.start.shown...shownNow)
    }

    func testAStartMovedPastTheEndTakesTheEndAlong() throws {
        var times = SleepFormTimes(start: try utc("2026-11-30T12:00:00Z"), end: try utc("2026-11-30T13:00:00Z"),
                                   timeZone: madrid)
        let now = try utc("2026-11-30T15:00:00Z")
        times.start.shown += 30 * 60
        let end = times.end.shown
        times.keepEndAfterStart(now: now)
        XCTAssertEqual(times.end.shown, end)
        times.start.shown += 60 * 60
        times.keepEndAfterStart(now: now)
        XCTAssertEqual(times.end.shown, times.start.shown)
    }

    /// Madrid skips 02:00–02:59 on 29 March 2026: a typed 02:30 is a time
    /// the form's zone has not, 01:30 and 03:30 are times it has, in either
    /// field. The wall times count in GMT.
    func testATypedTimeIsSkippedOnlyWhereTheFormsZoneSkipsIt() throws {
        let times = SleepFormTimes(start: try utc("2026-03-28T22:00:00Z"), end: try utc("2026-03-29T05:00:00Z"),
                                   timeZone: madrid)
        for field in [SleepRecordField.start, .end] {
            XCTAssertTrue(times.isSkipped(field, shown: try utc("2026-03-29T02:30:00Z")), "\(field)")
            XCTAssertFalse(times.isSkipped(field, shown: try utc("2026-03-29T01:30:00Z")), "\(field)")
            XCTAssertFalse(times.isSkipped(field, shown: try utc("2026-03-29T03:30:00Z")), "\(field)")
        }
    }

    /// A record ahead of the clock still shows its own times, and the save
    /// refuses them.
    func testAStoredFutureTimeIsInsideItsPickersRange() throws {
        let now = try utc("2026-11-30T12:00:00Z")
        let times = SleepFormTimes(start: now.addingTimeInterval(3600), end: now.addingTimeInterval(7200),
                                   timeZone: madrid)
        XCTAssertTrue(times.startRange(now: now).contains(times.start.shown))
        XCTAssertTrue(times.endRange(now: now).contains(times.end.shown))
    }

    /// 02:50 to 02:10, twenty minutes over the hour Madrid repeats: the end's
    /// wall time reads earlier, and opening or moving the start within the
    /// sleep must not change it.
    func testASleepOverTheRepeatedHourKeepsItsEnd() throws {
        let start = try utc("2026-10-25T00:50:00Z"), end = try utc("2026-10-25T01:10:00Z")
        let now = try utc("2026-10-25T09:00:00Z")
        var times = SleepFormTimes(start: start, end: end, timeZone: madrid)
        XCTAssertLessThan(times.end.shown, times.start.shown)
        XCTAssertTrue(times.endRange(now: now).contains(times.end.shown))
        times.start.shown -= 60 * 60
        times.keepEndAfterStart(now: now)
        XCTAssertEqual(times.resolved(isOpen: false, now: now).end, .at(end))
    }

    /// Madrid's 02:00–02:59 on 25 October 2026 is 00:00–00:59 UTC, then
    /// 01:00–01:59 UTC. A touched time keeps its pass, and the length with it.
    func testATimeTouchedInTheRepeatedHourStaysInItsPass() throws {
        let now = try utc("2026-10-25T09:00:00Z")
        let cases: [(start: String, end: String, startBy: Double, endBy: Double)] = [
            ("2026-10-25T00:50:00Z", "2026-10-25T01:10:00Z", 0, 5),
            ("2026-10-25T01:10:00Z", "2026-10-25T01:50:00Z", 0, -10),
            ("2026-10-25T01:10:00Z", "2026-10-25T01:50:00Z", 5, 0),
            ("2026-10-24T21:00:00Z", "2026-10-25T01:10:00Z", 0, 5),
            ("2026-10-24T21:00:00Z", "2026-10-25T00:10:00Z", 0, 5),
        ]
        for (from, to, startBy, endBy) in cases {
            let start = try utc(from), end = try utc(to)
            var times = SleepFormTimes(start: start, end: end, timeZone: madrid)
            times.start.shown += startBy * 60
            times.keepEndAfterStart(now: now)
            times.end.shown += endBy * 60
            XCTAssertTrue(times.endRange(now: now).contains(times.end.shown), "\(from) \(to)")
            let saved = times.resolved(isOpen: false, now: now)
            XCTAssertEqual(saved.start, start + startBy * 60, "\(from) \(to)")
            XCTAssertEqual(saved.end, .at(end + endBy * 60), "\(from) \(to)")
        }
    }

    /// 02:10 the second time: 02:50 was twenty minutes ago, and reads later.
    func testTheFirstPassCanBeChosenFromTheSecond() throws {
        let now = try utc("2026-10-25T01:10:00Z"), start = try utc("2026-10-25T00:50:00Z")
        var times = SleepFormTimes(start: now, end: now, timeZone: madrid)
        times.start.shown = SleepWallTime.shown(start, timeZone: madrid)
        XCTAssertTrue(times.startRange(now: now - 60).contains(times.start.shown))
        XCTAssertEqual(times.startRange(now: now).upperBound, try utc("2026-10-25T02:59:00Z"))
        times.keepEndAfterStart(now: now)
        XCTAssertEqual(times.resolved(isOpen: true, now: now).start, start)
        XCTAssertEqual(times.resolved(isOpen: false, now: now).end, .at(now))

        // Hours later the end can still be set to a wall time before the start.
        let later = try utc("2026-10-25T09:00:00Z")
        times = SleepFormTimes(start: later, end: later, timeZone: madrid)
        times.start.shown = SleepWallTime.shown(start, timeZone: madrid)
        times.keepEndAfterStart(now: later)
        XCTAssertEqual(times.endRange(now: later).lowerBound, try utc("2026-10-25T02:00:00Z"))
        times.end.shown = SleepWallTime.shown(now, timeZone: madrid)
        let saved = times.resolved(isOpen: false, now: later)
        XCTAssertEqual(saved.start, start)
        XCTAssertEqual(saved.end, .at(now))
    }

    /// The picker reaches 02:59 for the first pass, and the same time in the
    /// second is still ahead: refused, never stored as a sleep of no length.
    func testAnEndAheadInTheSecondPassIsRefused() throws {
        let lordHowe = try XCTUnwrap(TimeZone(identifier: "Australia/Lord_Howe"))
        // The form's start and end, then what is set in it and what it means.
        let cases: [(zone: TimeZone, now: String, start: String, end: String,
                     newStart: String?, newEnd: String, resolved: String)] = [
            (madrid, "2026-10-25T01:10:20Z", "2026-10-25T01:10:20Z", "2026-10-25T01:10:20Z",
             nil, "2026-10-25T02:30:00Z", "2026-10-25T01:30:00Z"),
            (madrid, "2026-10-25T01:10:20Z", "2026-10-25T01:10:20Z", "2026-10-25T01:10:20Z",
             "2026-10-25T02:30:00Z", "2026-10-25T02:20:00Z", "2026-10-25T01:20:00Z"),
            (madrid, "2026-10-25T01:10:20Z", "2026-10-25T01:02:10Z", "2026-10-25T01:08:10Z",
             nil, "2026-10-25T02:40:00Z", "2026-10-25T01:40:00Z"),
            (lordHowe, "2027-04-03T15:10:00Z", "2027-04-03T15:10:00Z", "2027-04-03T15:10:00Z",
             nil, "2027-04-04T01:50:00Z", "2027-04-03T15:20:00Z"),
        ]
        for (zone, nowText, start, end, newStart, newEnd, resolved) in cases {
            let now = try utc(nowText)
            var times = SleepFormTimes(start: try utc(start), end: try utc(end), timeZone: zone)
            if let newStart {
                times.start.shown = try utc(newStart)
                times.keepEndAfterStart(now: now)
            }
            times.end.shown = try utc(newEnd)
            XCTAssertTrue(times.endRange(now: now).contains(times.end.shown), newEnd)
            let saved = times.resolved(isOpen: false, now: now)
            XCTAssertEqual(saved.end, .at(try utc(resolved)), newEnd)
            let draft = SleepRecordDraft(id: nil, start: saved.start, end: saved.end, type: .nap)
            XCTAssertEqual(SleepRecordCheck.problem(with: draft, among: [], saneMinutes: nil, now: now),
                           .futureTime(.end), newEnd)
        }
    }

    /// 02:10:30 the first time: an end set to 02:10 is in its minute, not an
    /// hour later in the second pass.
    func testAnEndInTheStartsMinuteStaysInItsPass() throws {
        let now = try utc("2026-10-25T09:00:00Z")
        var times = SleepFormTimes(start: try utc("2026-10-25T00:10:30Z"), end: try utc("2026-10-25T00:50:00Z"),
                                   timeZone: madrid)
        times.end.shown = try utc("2026-10-25T02:10:00Z")
        XCTAssertEqual(times.resolved(isOpen: false, now: now).end, .at(try utc("2026-10-25T00:10:00Z")))
    }

    /// Before the clocks go back, the second pass is not offered or taken.
    func testTheSecondPassIsNotTakenBeforeItComes() throws {
        let now = try utc("2026-10-25T00:55:00Z"), opened = try utc("2026-10-25T00:30:00Z")
        var times = SleepFormTimes(start: opened, end: opened, timeZone: madrid)
        times.end.shown += 5 * 60
        times.start.shown += 15 * 60
        times.keepEndAfterStart(now: now)
        XCTAssertEqual(times.end.shown, times.start.shown)
        XCTAssertEqual(times.endRange(now: now).lowerBound, times.start.shown)
        XCTAssertEqual(times.resolved(isOpen: false, now: now).end, .at(opened + 15 * 60))
    }

    func testOneTimeAloneIsPickedAsTheFormWouldSaveIt() throws {
        let start = try utc("2026-03-29T00:10:00Z"), end = try utc("2026-03-29T04:00:00Z")
        let now = try utc("2026-03-29T09:00:00Z")
        let times = SleepFormTimes(start: start, end: end, timeZone: madrid)
        XCTAssertEqual(times.picked(.start, now: now), start)
        XCTAssertEqual(times.picked(.end, now: now), end)
        for (field, time) in [(SleepRecordField.start, \SleepFormTimes.start), (.end, \.end)] {
            var skipped = times
            skipped[keyPath: time].shown = try utc("2026-03-29T02:30:00Z")
            XCTAssertNil(skipped.picked(field, now: now), "the clocks skip 02:30")
        }
    }
}
