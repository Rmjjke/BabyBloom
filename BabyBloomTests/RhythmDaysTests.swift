import XCTest
import SwiftUI
import UIKit
@testable import BabyBloom

#if targetEnvironment(simulator)
/// The Rhythm screen's Days as VoiceOver and a UI test find it, the words of
/// a day row, and its texts' fit on a 320-pt phone in every language.
@MainActor
final class RhythmDaysTests: XCTestCase {

    private let accessibility = HostedAccessibility()
    private let calendar = Calendar.current
    /// The 320-pt phone's column: the screen less the 16-pt margins.
    private let column: CGFloat = 320 - 2 * 16
    /// Inside a card on that column.
    private var cardLine: CGFloat { column - 2 * BBTheme.Spacing.md }

    override func tearDown() {
        accessibility.close()
        FitLanguage.restore()
        super.tearDown()
    }

    private var today: Date { calendar.startOfDay(for: AppClock.now) }
    private func date(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }
    private func at(_ date: Date, _ minutes: Int) -> Date { calendar.date(byAdding: .minute, value: minutes, to: date)! }

    /// Dates 5…1 logged in full (19:30 to 07:00, naps at 10:00, 13:30 and
    /// 17:00), one nap on date 8, nothing on date 7, and today from midnight.
    private func reading(access: SleepDayFeed.Access) -> SleepDayFeed.Reading {
        var pieces = [SleepPiece(start: at(date(8), 10 * 60), end: at(date(8), 11 * 60), type: .nap)]
        for back in (1...5).reversed() {
            pieces.append(SleepPiece(start: at(date(back + 1), 19 * 60 + 30), end: at(date(back), 7 * 60), type: .night))
            for nap in [10 * 60, 13 * 60 + 30, 17 * 60] {
                pieces.append(SleepPiece(start: at(date(back), nap), end: at(date(back), nap + 60), type: .nap))
            }
        }
        pieces.append(SleepPiece(start: at(date(1), 19 * 60 + 30), end: at(today, 7 * 60), type: .night))
        let baby = SleepBabyTerms(birthDate: calendar.date(byAdding: .month, value: -8, to: today)!,
                                  gestationalWeeks: nil, wakeMinutes: 420, bedtimeMinutes: nil, napCountManual: nil)
        return SleepDayFeed.read(pieces, firstRecord: date(8), baby: baby, access: access,
                                 now: max(AppClock.now, at(today, 7 * 60 + 1)), calendar: calendar)
    }

    // MARK: - VoiceOver and UI tests

    /// A row opens nothing: none is a button. Each reads its full date and
    /// the sleep day, never the dash, and carries the date's identifier. The
    /// lock row below is a button by design, so the check stays on the rows.
    func testNoDayIsAButtonAndEachReadsItsDateAndSleepDay() throws {
        FitLanguage.real(.en).apply()
        let reading = reading(access: .premium)
        XCTAssertEqual(Set(reading.rows.map(\.kind.name)), ["full", "partial", "today", "none"])
        // The end line shows when older records exist; this reading has none.
        XCTAssertNil(reading.footer)
        let ended = SleepDayFeed.Reading(rows: reading.rows, footer: .end)
        let root = try accessibility.host(RhythmDaysView(reading: ended, onUnlock: {}).frame(width: column),
                                          size: CGSize(width: 320, height: 2400))
        let days = accessibility.elements(root, automation: true).filter { $0.identifier.hasPrefix("rhythm.day.") }
        XCTAssertEqual(days.map(\.identifier), reading.rows.map { "rhythm.day.\(RhythmDayText.identifier($0.date))" })
        for (element, row) in zip(days, reading.rows) {
            XCTAssertFalse(element.traits.contains(.button), "\(element)")
            XCTAssertEqual(element.label, RhythmDayText.fullDate(row.date))
            XCTAssertEqual(element.value, RhythmDayText.value(row))
            XCTAssertFalse(element.value.contains("—"), "\(element)")
        }
        let identifiers = accessibility.elements(root, automation: true).map(\.identifier)
        XCTAssertTrue(identifiers.contains("rhythm.days.key"), "\(identifiers)")
        XCTAssertTrue(identifiers.contains("rhythm.days.end"), "\(identifiers)")
    }

    /// Eight days of records fit the free window: no lock row. With older
    /// records the lock row is the one button below the days.
    func testTheLockRowIsTheOneButtonAndAnEmptyFeedShowsItsLine() throws {
        FitLanguage.real(.en).apply()
        XCTAssertEqual(reading(access: .free).footer, nil)
        let locked = SleepDayFeed.Reading(rows: reading(access: .free).rows, footer: .locked)
        let lockedRoot = try accessibility.host(RhythmDaysView(reading: locked, onUnlock: {}).frame(width: column),
                                                size: CGSize(width: 320, height: 2400))
        let buttons = accessibility.elements(lockedRoot, automation: true).filter { $0.traits.contains(.button) }
        XCTAssertEqual(buttons.count, 1, "\(buttons)")
        XCTAssertFalse(locked.rows.isEmpty)
        let empty = SleepDayFeed.Reading(rows: [], footer: nil)
        let root = try accessibility.host(RhythmDaysView(reading: empty, onUnlock: {}).frame(width: column),
                                          size: CGSize(width: 320, height: 800))
        let identifiers = accessibility.elements(root, automation: true).map(\.identifier)
        XCTAssertTrue(identifiers.contains("rhythm.days.empty"), "\(identifiers)")
        XCTAssertFalse(identifiers.contains("rhythm.days.end"), "\(identifiers)")
    }

    // MARK: - The words

    func testTodayAndYesterdayAreTheAppsDayWordsAndOtherDatesTheirWeekday() {
        for language in [SupportedLanguage.en, .ru, .es] {
            FitLanguage.real(language).apply()
            XCTAssertEqual(RhythmDayText.date(today, today: today, calendar: calendar), "medication.day_today".l)
            XCTAssertEqual(RhythmDayText.date(date(1), today: today, calendar: calendar), "medication.day_yesterday".l)
            let other = RhythmDayText.date(date(2), today: today, calendar: calendar)
            XCTAssertNotEqual(other, "medication.day_yesterday".l)
            XCTAssertTrue(other.contains("\(calendar.component(.day, from: date(2)))"), "\(language) \(other)")
            XCTAssertEqual(other.first.map { String($0).uppercased() }, other.first.map(String.init),
                           "\(language) \(other) starts a row")
        }
        FitLanguage.real(.en).apply()
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7))!
        XCTAssertEqual(RhythmDayText.date(monday, today: today, calendar: calendar), "Mon, Dec 7")
        XCTAssertEqual(RhythmDayText.fullDate(monday), "Monday, December 7")
        XCTAssertEqual(RhythmDayText.identifier(monday), "2026-12-07")
    }

    func testEachKindReadsItsOwnSentence() throws {
        FitLanguage.real(.en).apply()
        let reading = reading(access: .premium)
        let full = try XCTUnwrap(reading.rows.first { $0.kind.name == "full" })
        // 19:30 to 07:00 and three naps of an hour.
        XCTAssertEqual(RhythmDayText.figure(full), DurationText.minutes(870))
        // A number keeps its unit with a no-break space.
        func spaced(_ text: String) -> String { text.replacingOccurrences(of: "\u{00A0}", with: " ") }
        XCTAssertEqual(spaced(RhythmDayText.value(full)), "Total 14 h 30 min. Night 11 h 30 min, 0 wakings. 3 naps, 3 h.")
        let partial = try XCTUnwrap(reading.rows.first { $0.date == date(8) })
        XCTAssertEqual(RhythmDayText.figure(partial), "—")
        XCTAssertEqual(spaced(RhythmDayText.value(partial)), "Not logged in full: 1 h of sleep logged.")
        let none = try XCTUnwrap(reading.rows.first { $0.date == date(7) })
        XCTAssertEqual(RhythmDayText.value(none), "No sleep logged.")
        let now = try XCTUnwrap(reading.rows.first { $0.date == today })
        XCTAssertEqual(RhythmDayText.figure(now), "—")
        XCTAssertTrue(RhythmDayText.value(now).hasPrefix("So far: "), RhythmDayText.value(now))
    }

    // MARK: - Time

    /// The screen's whole path, the two fetches included, on the seeded 120
    /// dates: inside the 250 ms the pure read is held to.
    func testTheReadFromTheStoreStaysInTime() throws {
        let store = try SeededStore(.history120, at: "2026-12-12T15:00:00")
        _ = SleepDayFeed.read(in: store.context, baby: store.baby, access: .premium, now: store.now, calendar: calendar)
        let clock = ContinuousClock()
        var reading: SleepDayFeed.Reading?
        let elapsed = clock.measure {
            reading = SleepDayFeed.read(in: store.context, baby: store.baby, access: .premium, now: store.now,
                                        calendar: calendar)
        }
        let ms = Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000
        print("SleepDayFeed from the store, history120: \(Int(ms.rounded())) ms")
        XCTAssertEqual(reading?.rows.count, 120)
        XCTAssertLessThan(ms, 250)
    }

    // MARK: - The one-line row

    /// The look's 120 and 104 hold until a language's longest date or figure
    /// needs more; on the iPad's 608 card line the strip then keeps 368.
    func testTheOneLineColumnsGrowToTheLongestTextOnly() {
        typealias Columns = RhythmDayRow.Columns
        XCTAssertEqual(Columns(widestDate: 80, widestFigure: 90), .least)
        XCTAssertEqual(Columns(widestDate: 130.2, widestFigure: 118.4), Columns(date: 131, figure: 119))
        XCTAssertEqual(Columns.least.strip(in: 608), 368)
    }

    // MARK: - Fit at Large on a 320-pt phone

    /// The Sleep tab's row, the key line, the end line and the empty text
    /// break between words only, in every shipped language and both
    /// pseudo-languages. A row's date and the longest figure share one line in
    /// every shipped language; past that (the pseudo-languages) the row puts
    /// the figure under the date, never cutting either.
    func testEveryWordIsWholeAndADateKeepsItsFigureOnOneLine() throws {
        let current = UIApplication.shared.preferredContentSizeCategory
        try XCTSkipUnless(current == .large, "the case is measured at Large; the device is at \(current.rawValue)")
        let body = BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular)
        let footnote = BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular)
        let link = BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded)
        let figureFont = BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold).monospacedDigit()
        // The link row keeps a spacer and the chevron beside its words.
        let linkRoom = cardLine - 2 * BBTheme.Spacing.sm - 13
        // A year of dates, every weekday in every month.
        let year = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let dates = stride(from: 0, to: 365, by: 5).map { calendar.date(byAdding: .day, value: $0, to: year)! }
        var misses: [String] = []
        for language in FitLanguage.all {
            language.apply()
            for (key, font, room) in [("rhythm.title", link, linkRoom), ("rhythm.days.key", footnote, column),
                                      ("rhythm.days.end", footnote, column), ("rhythm.days.empty", body, cardLine)] {
                let widest = FitMeasure.widestUnit(key.l, font: font)
                if widest > room { misses.append("\(language) \(key): \(widest) in \(room)") }
            }
            let words = dates.map { RhythmDayText.date($0, today: today, calendar: calendar) }
                + ["medication.day_today".l, "medication.day_yesterday".l]
            let date = words.map { FitMeasure.wordWidth($0, font: body) }.max() ?? 0
            let figure = [1438, 1388, 1088, 838].map { FitMeasure.wordWidth(DurationText.minutes($0), font: figureFont) }
                .max() ?? 0
            if case .real = language, date + BBTheme.Spacing.sm + figure > cardLine {
                misses.append("\(language) date \(date) + figure \(figure) in \(cardLine)")
            }
        }
        XCTAssertEqual(misses, [])
    }
}

private extension SleepDayFeed.Kind {
    var name: String {
        switch self {
        case .full: "full"
        case .partial: "partial"
        case .today: "today"
        case .none: "none"
        }
    }
}
#endif
