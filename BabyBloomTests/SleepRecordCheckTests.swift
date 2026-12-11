import SwiftUI
import XCTest
@testable import BabyBloom

/// The check every saved sleep passes, whichever screen it comes from.
final class SleepRecordCheckTests: XCTestCase {

    /// A whole minute, so an offset in minutes is a whole minute too.
    private let now = Date(
        timeIntervalSinceReferenceDate: 800_000_040 - 800_000_040.truncatingRemainder(dividingBy: 60)
    )

    private func ago(_ minutes: Double, seconds: Double = 0) -> Date {
        now.addingTimeInterval(-minutes * 60 + seconds)
    }

    private func piece(_ from: Double, _ to: Double?, type: SleepEntry.SleepType = .nap) -> SleepPiece {
        SleepPiece(start: ago(from), end: to.map { ago($0) }, type: type)
    }

    private func draft(_ from: Double, _ to: Double, id: UUID? = nil) -> SleepRecordDraft {
        SleepRecordDraft(id: id, start: ago(from), end: .at(ago(to)), type: .nap)
    }

    private func problem(_ draft: SleepRecordDraft, _ records: [SleepPiece] = [],
                         sane: Int? = 240) -> SleepRecordProblem? {
        SleepRecordCheck.problem(with: draft, among: records, saneMinutes: sane, now: now)
    }

    // MARK: Overlap

    func testAnOverlapNamesTheOtherRecordAndTheTimeInsideIt() {
        let other = piece(120, 60)
        XCTAssertEqual(problem(draft(90, 30), [other]), .overlap(other, .start))
        XCTAssertEqual(problem(draft(150, 90), [other]), .overlap(other, .end))
        XCTAssertEqual(problem(draft(150, 30), [other]), .overlap(other, .end), "the draft covers it whole")
    }

    func testSleepsThatTouchDoNotOverlap() {
        let other = piece(120, 60)
        XCTAssertNil(problem(draft(60, 30), [other]))
        XCTAssertNil(problem(draft(150, 120), [other]))
    }

    func testTheRunningSleepIsNamedFirstThenTheEarliest() {
        let early = piece(200, 180), late = piece(170, 150), running = piece(100, nil)
        XCTAssertEqual(problem(draft(210, 90), [late, running, early]), .overlap(running, .end))
        XCTAssertEqual(problem(draft(210, 140), [late, early]), .overlap(early, .end))
        XCTAssertNil(problem(draft(140, 100), [running]), "a sleep from before the timer can be added")
    }

    func testAnEditLeavesTheRecordItselfOut() {
        let edited = piece(120, 60), other = piece(50, 20)
        XCTAssertNil(problem(draft(130, 55, id: edited.id), [edited, other]))
        XCTAssertEqual(problem(draft(130, 40, id: edited.id), [edited, other]), .overlap(other, .end))
    }

    func testAStillRunningDraftOverlapsEverySleepAfterItsStart() {
        let later = piece(40, 20)
        let open = SleepRecordDraft(id: nil, start: ago(60), end: .open, type: .nap)
        XCTAssertEqual(problem(open, [later]), .overlap(later, .start))
        let after = SleepRecordDraft(id: nil, start: ago(20), end: .open, type: .nap)
        XCTAssertNil(problem(after, [later]))
    }

    func testAStoredRecordOfNoLengthBlocksNothingButADraftOfNoneIsChecked() {
        let other = piece(120, 60)
        XCTAssertEqual(problem(draft(90, 90), [other]), .overlap(other, .start))
        XCTAssertNil(problem(draft(120, 60), [piece(90, 90)]))
        // An end before the start, as 1.4.0 forms could store it.
        XCTAssertNil(problem(draft(120, 60), [piece(90, 100)]))
    }

    /// A timer's 13:20:40 reads 13:20 in the form.
    func testTheSecondsNoFormShowsAreNotAnOverlapAndAreNotStoredAsOne() {
        let before = SleepPiece(start: ago(120, seconds: 10), end: ago(60, seconds: 40), type: .nap)
        XCTAssertNil(problem(draft(60, 30), [before]))
        let met = SleepRecordCheck.aligned(start: ago(60), end: ago(30), ignoring: nil, among: [before])
        XCTAssertEqual(met.start, before.end)
        XCTAssertEqual(met.end, ago(30))

        let running = SleepPiece(start: ago(30, seconds: 10), end: nil, type: .nap)
        let ended = SleepRecordDraft(id: nil, start: ago(50), end: .at(ago(30, seconds: 40)), type: .nap)
        XCTAssertNil(problem(ended, [running]))
        XCTAssertEqual(SleepRecordCheck.aligned(start: ago(50), end: ago(30, seconds: 40),
                                                ignoring: nil, among: [running]).end, running.start)
    }

    /// In one minute only the start is joined, and the end goes no earlier.
    func testWithinOneMinuteOnlyTheStartIsJoined() {
        let after = SleepPiece(start: ago(60, seconds: 30), end: ago(10), type: .nap)
        XCTAssertEqual(SleepRecordCheck.aligned(start: ago(60), end: ago(60, seconds: 50),
                                                ignoring: nil, among: [after]).end, ago(60, seconds: 50))
        let before = SleepPiece(start: ago(90), end: ago(60, seconds: 40), type: .nap)
        let met = SleepRecordCheck.aligned(start: ago(60), end: ago(60), ignoring: nil, among: [before])
        XCTAssertEqual(met.start, before.end)
        XCTAssertEqual(met.end, before.end)
    }

    /// No form saves over a running sleep, so its stop, from the Lock Screen
    /// too, never ends on top of a record that passed the check.
    func testNoDraftThatPassesCanMeetTheTimersLaterStop() {
        let running = piece(60, nil)
        for from in stride(from: 100.0, through: 0, by: -5) {
            for to in stride(from: from, through: 0, by: -5) where problem(draft(from, to), [running]) == nil {
                let saved = SleepPiece(start: ago(from), end: ago(to), type: .nap)
                XCTAssertNil(SleepRecordCheck.overlapped(start: running.start, end: now, ignoring: [running.id],
                                                         among: [saved]), "\(from)–\(to)")
            }
        }
    }

    // MARK: Order, future, length

    func testOnlyTheFirstProblemShows() {
        let other = piece(400, 10)
        let tooLong = draft(500, -5)
        XCTAssertEqual(problem(SleepRecordDraft(id: nil, start: nil, end: .at(ago(-5)), type: .nap), [other]),
                       .skippedTime(.start))
        XCTAssertEqual(problem(SleepRecordDraft(id: nil, start: ago(500), end: .at(nil), type: .nap), [other]),
                       .skippedTime(.end))
        XCTAssertEqual(problem(tooLong, [other]), .futureTime(.end))
        XCTAssertEqual(problem(draft(-5, -10), [other]), .futureTime(.start))
        XCTAssertEqual(problem(draft(500, 5), [other]), .overlap(other, .end))
        XCTAssertEqual(problem(draft(500, 5)), .length(minutes: 495, .end))
    }

    /// The minutes a form shows: an end in the start's minute is no length,
    /// an end a minute on is one.
    func testAFinishedSleepEndingInItsStartsMinuteHasNoLength() {
        XCTAssertEqual(problem(draft(0, 0)), .noLength)
        XCTAssertEqual(problem(draft(45, 45)), .noLength)
        XCTAssertEqual(problem(SleepRecordDraft(id: nil, start: ago(45), end: .at(ago(45, seconds: 50)), type: .nap)),
                       .noLength)
        XCTAssertEqual(problem(draft(45, 50)), .noLength, "an end before the start is saved as the start")
        XCTAssertNil(problem(draft(1, 0)))
        XCTAssertNil(problem(SleepRecordDraft(id: nil, start: ago(1), end: .open, type: .nap)))
        XCTAssertNil(SleepRecordCheck.problem(with: draft(0, 0), among: [], saneMinutes: 240,
                                              refusesNoLength: false, now: now))
        XCTAssertEqual(SleepRecordProblem.noLength.field, .end)
    }

    func testTheLengthIsAskedAboutOnlyAboveTheSaneOne() {
        XCTAssertNil(problem(draft(240, 0)))
        XCTAssertEqual(problem(draft(241, 0)), .length(minutes: 241, .end))
        XCTAssertEqual(problem(SleepRecordDraft(id: nil, start: ago(300), end: .open, type: .nap)),
                       .length(minutes: 300, .start))
        XCTAssertNil(problem(draft(600, 0), sane: nil))
    }

    func testA23HourNapIsAboveTheTableAtEveryAge() {
        for months in [0, 5, 12, 36, 60] {
            let birth = Calendar.current.date(byAdding: .month, value: -months, to: now)!
            let sane = SleepRecordCheck.saneMinutes(type: .nap, birthDate: birth, gestationalWeeks: 40, start: now)
            let row = SleepUsualTable.rows[min(months, SleepUsualTable.lastMonth)]
            XCTAssertEqual(sane, row.saneNap)
            XCTAssertEqual(SleepRecordCheck.saneMinutes(type: .night, birthDate: birth, gestationalWeeks: 40,
                                                        start: now), row.saneNight)
            XCTAssertEqual(problem(draft(23 * 60, 0), sane: sane), .length(minutes: 23 * 60, .end))
        }
    }

    // MARK: Delete and Undo

    func testOnlyASleepThatEndedOverFiveHoursAgoAsksFirst() {
        XCTAssertEqual(SleepRecordDeletion.step(end: nil, now: now), .cancelsTimer)
        XCTAssertEqual(SleepRecordDeletion.step(end: ago(300), now: now), .immediate)
        XCTAssertEqual(SleepRecordDeletion.step(end: ago(301), now: now), .asks)
    }

    func testASnapshotBringsBackEveryField() {
        let entry = SleepEntry(startTime: ago(120), type: .night, location: .stroller)
        entry.endTime = ago(60)
        entry.notes = "n"
        entry.createdAt = ago(59)
        let restored = SleepRecordSnapshot(entry, among: []).makeEntry()
        XCTAssertEqual(restored.id, entry.id)
        XCTAssertEqual(restored.startTime, entry.startTime)
        XCTAssertEqual(restored.endTime, entry.endTime)
        XCTAssertEqual(restored.type, .night)
        XCTAssertEqual(restored.location, .stroller)
        XCTAssertEqual(restored.notes, "n")
        XCTAssertEqual(restored.createdAt, entry.createdAt)
    }

    func testUndoIsRefusedOnlyByASleepThatTookTheTimeSince() {
        let entry = SleepEntry(startTime: ago(120), type: .nap)
        entry.endTime = ago(60)
        let paired = piece(100, 80)
        let snapshot = SleepRecordSnapshot(entry, among: [SleepPiece(entry), paired])
        XCTAssertNil(snapshot.timeTaken(among: [paired]), "it overlapped before the delete")
        let finished = piece(70, 30), running = piece(65, nil)
        XCTAssertEqual(snapshot.timeTaken(among: [paired, finished]), finished)
        XCTAssertEqual(snapshot.timeTaken(among: [finished, running]), running)
    }
}

/// The wall clock a form holds, and the picker that shows it.
final class SleepWallTimeTests: XCTestCase {

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    /// Lisbon skips 01:00–01:59 on 28 March 2027, Madrid 02:00–02:59.
    func testASkippedTimeResolvesToNothing() throws {
        for (zone, skipped, kept) in [("Europe/Lisbon", "2027-03-28T01:30:00Z", "2027-03-28T02:30:00Z"),
                                      ("Europe/Madrid", "2027-03-28T02:30:00Z", "2027-03-28T01:30:00Z")] {
            let timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            var time = SleepWallTime(date("2027-03-28T12:00:00Z"), timeZone: timeZone)
            time.shown = date(skipped)
            XCTAssertEqual(time.candidates(in: timeZone), [], zone)
            time.shown = date(kept)
            XCTAssertEqual(time.candidates(in: timeZone).count, 1, zone)
            let resolved = try XCTUnwrap(time.candidates(in: timeZone).first, zone)
            XCTAssertEqual(SleepWallTime.shown(resolved, timeZone: timeZone), date(kept), zone)
        }
    }

    func testAnUntouchedTimeKeepsItsSecondsAndItsPassOfARepeatedHour() throws {
        let lisbon = try XCTUnwrap(TimeZone(identifier: "Europe/Lisbon"))
        // 01:30:25 the second time, after the clocks went back.
        let second = date("2026-10-25T01:30:25Z")
        var time = SleepWallTime(second, timeZone: lisbon)
        XCTAssertEqual(time.shown, date("2026-10-25T01:30:00Z"))
        XCTAssertEqual(time.candidates(in: lisbon), [second])
        time.shown = date("2026-10-25T03:00:00Z")
        XCTAssertEqual(time.candidates(in: lisbon), [date("2026-10-25T03:00:00Z")])
        time.shown = date("2026-10-25T01:35:00Z")
        XCTAssertEqual(time.candidates(in: lisbon), [date("2026-10-25T01:35:00Z"), date("2026-10-25T00:35:00Z")],
                       "its own pass first")
    }

    /// The form rests on it: a compact picker counts in the zone it is given,
    /// not in the device's, under the app's own calendar too.
    @MainActor
    func testACompactPickerCountsInTheZoneItIsGiven() throws {
        // Around the picker's own: on a device in GMT the default would pass.
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let view = DatePicker("", selection: .constant(date("2027-03-28T02:30:00Z")))
            .datePickerStyle(.compact)
            .sleepWallClock()
            .environment(\.timeZone, tokyo)
            .appLanguageEnvironmentForProbe()
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))

        let picker = try XCTUnwrap(Self.datePicker(in: host.view), "no UIDatePicker in the hosted view")
        let zone = picker.timeZone ?? picker.calendar.timeZone
        XCTAssertEqual(zone.secondsFromGMT(for: picker.date), 0)
        XCTAssertEqual(picker.date, date("2027-03-28T02:30:00Z"))
    }

    @MainActor
    private static func datePicker(in view: UIView) -> UIDatePicker? {
        if let picker = view as? UIDatePicker { return picker }
        for child in view.subviews {
            if let found = datePicker(in: child) { return found }
        }
        return nil
    }
}

private extension View {
    /// As the app's window sets it, outside the picker's own environment.
    func appLanguageEnvironmentForProbe() -> some View {
        appLanguageEnvironment(LocalizationManager.shared.language)
    }
}
