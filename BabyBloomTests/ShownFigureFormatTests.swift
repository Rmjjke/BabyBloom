import XCTest
@testable import BabyBloom

/// Figures a screen writes with a unit, each in the language where its old
/// form read wrong: the hours of «… ago», a feed total at the minute's edge,
/// the "a little earlier" summary, a history row's length and a source line.
@MainActor
final class ShownFigureFormatTests: XCTestCase {

    private var previous: SupportedLanguage = .en

    override func setUp() {
        super.setUp()
        previous = LocalizationManager.shared.language
    }

    override func tearDown() {
        LocalizationManager.shared.setLanguage(previous)
        super.tearDown()
    }

    /// No-break spaces as plain ones and word joiners gone, so an expected
    /// text reads as the parent sees it.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{2060}", with: "")
    }

    // MARK: «… ago»

    func testAgoKeepsTheMinutesPastTheHourInRussian() {
        LocalizationManager.shared.setLanguage(.ru)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        // 2 h 55 min read «2 ч назад» when the hours were floored alone.
        XCTAssertEqual(plain(ReportFormat.ago(from: now.addingTimeInterval(-(2 * 3600 + 55 * 60)), to: now)),
                       "2 ч 55 мин назад")
        XCTAssertEqual(plain(ReportFormat.ago(from: now.addingTimeInterval(-3 * 3600), to: now)), "3 ч назад")
        XCTAssertEqual(plain(ReportFormat.ago(from: now.addingTimeInterval(-59 * 60), to: now)), "59 мин назад")
    }

    // MARK: Feed total

    func testTheFeedTotalFloorsAtTheMinuteEdgeAsEveryTotalDoes() {
        LocalizationManager.shared.setLanguage(.en)
        // A sum a hair under 3 min from durations carried in seconds: a raw
        // `Int(total / 60)` read it as «2 min».
        XCTAssertEqual(FeedingView.totalText([90, 89.9996]), DurationText.minutes(3))
        XCTAssertEqual(FeedingView.totalText([119.5]), DurationText.minutes(1))
        XCTAssertEqual(FeedingView.totalText([]), DurationText.minutes(0))
    }

    // MARK: "A little earlier" summary

    func testTheEarlierTimesSummaryNamesItsUnitInJapanese() {
        LocalizationManager.shared.setLanguage(.ja)
        let summary = SleepScheduleView.earlierSummary([5, 10])
        XCTAssertEqual(plain(summary), "5分 · 10分")
        XCTAssertFalse(summary.contains(", "), "no Latin comma in Japanese: «\(summary)»")
        XCTAssertEqual(SleepScheduleView.earlierSummary([]), "sleeplog.earlier_times_none".l)
    }

    func testTheEarlierTimesSummaryWritesAnHourAsTheDurationsDo() {
        LocalizationManager.shared.setLanguage(.en)
        XCTAssertEqual(SleepScheduleView.earlierSummary([30, 90]),
                       ReportFormat.countList([DurationText.minutes(30), DurationText.minutes(90)]))
    }

    // MARK: History row length

    func testTheHistoryRowKeepsTheHalfCentimetreInRussian() {
        LocalizationManager.shared.setLanguage(.ru)
        // Whole centimetres read a saved 50.5 as «50 см» under the card's «50,5 см».
        XCTAssertEqual(GrowthEntryRow.lengthText(GrowthEntry(heightCm: 50.5)).map(plain), "50,5 см")
        XCTAssertEqual(GrowthEntryRow.lengthText(GrowthEntry(heightCm: 50)).map(plain), "50,0 см")
        XCTAssertNil(GrowthEntryRow.lengthText(GrowthEntry(weightKg: 3.5)))
    }

    // MARK: Source line

    func testTheSourceLineTakesTheLanguagesOwnColon() {
        LocalizationManager.shared.setLanguage(.ja)
        // Built as «label: title», Japanese read «出典: AAP：…», a Latin colon
        // before the title's own full-width one.
        XCTAssertEqual(SourceLine.text("source.aap_breastfeeding".l), "出典：AAP：母乳育児の頻度")
        LocalizationManager.shared.setLanguage(.fr)
        XCTAssertEqual(SourceLine.text("OMS"), "Source\u{00A0}: OMS")
        LocalizationManager.shared.setLanguage(.en)
        XCTAssertEqual(SourceLine.text("WHO"), "Source: WHO")
    }

    func testEveryTableAndItsWidgetCopyHoldsTheSourceLine() throws {
        let widget = try XCTUnwrap(
            Bundle.main.builtInPlugInsURL.flatMap { Bundle(url: $0.appendingPathComponent("BabyBloomWidget.appex")) },
            "the widget extension is not in the app bundle")
        XCTAssertEqual(SupportedLanguage.available.count, SupportedLanguage.allCases.count)
        for language in SupportedLanguage.available {
            for bundle in [Bundle.main, widget] {
                let url = try XCTUnwrap(bundle.url(forResource: language.rawValue, withExtension: "json"), "\(language)")
                let table = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
                let value = try XCTUnwrap(table["common.source_fmt"] as? String, "\(language) lacks common.source_fmt")
                XCTAssertEqual(value.components(separatedBy: "%@").count, 2, "\(language): «\(value)»")
            }
        }
    }

    func testBothSourceLinesComeFromTheKey() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["BabyBloom/Features/Onboarding/Pages/FactPage.swift",
                     "BabyBloom/Features/Growth/GrowthInsightCards.swift"] {
            let text = try String(contentsOf: root.appending(path: file), encoding: .utf8)
            XCTAssertTrue(text.contains("SourceLine.text("), "\(file) builds its source line without the key")
            XCTAssertFalse(text.contains("\"common.source\".l"), "\(file) still glues the label to a colon")
        }
    }

    func testTheHistoryRowLengthIsTheCardsLength() {
        for language in [SupportedLanguage.en, .es, .ja] {
            LocalizationManager.shared.setLanguage(language)
            let entry = GrowthEntry(heightCm: 61.5)
            XCTAssertEqual(GrowthEntryRow.lengthText(entry), Units.cm(61.5.appDecimal(1)), "\(language)")
        }
    }
}
