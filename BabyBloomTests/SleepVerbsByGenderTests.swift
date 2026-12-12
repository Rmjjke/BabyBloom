import XCTest
@testable import BabyBloom

/// The sleep verbs agree with the baby in ru and uk on every surface that
/// shows them: the app's buttons, the "Earlier" sheet, Home's title, the
/// widget's button, the Live Activity's stop and the "Still sleeping?"
/// notification. A language with one form, and English, read their one key.
/// Texts are the shipped files' own, so a missing `_fem` fails here.
@MainActor
final class SleepVerbsByGenderTests: XCTestCase {

    private var languageBefore = ""

    override func setUp() {
        super.setUp()
        languageBefore = LocalizationManager.shared.currentLanguage
    }

    override func tearDown() {
        LocalizationManager.shared.setLanguage(languageBefore)
        super.tearDown()
    }

    /// Each surface's text for a girl and for a boy.
    private struct Case {
        let language: String
        let girl: String
        let boy: String
    }

    private func check(_ cases: [Case], file: StaticString = #filePath, line: UInt = #line,
                       _ text: (Bool) -> String) {
        for item in cases {
            LocalizationManager.shared.setLanguage(item.language)
            XCTAssertEqual(text(true), item.girl, "\(item.language) girl", file: file, line: line)
            XCTAssertEqual(text(false), item.boy, "\(item.language) boy", file: file, line: line)
        }
    }

    // MARK: The app

    func testTheLogButtonsTakeTheBabysForm() {
        check([Case(language: "ru", girl: "Уснула", boy: "Уснул"),
               Case(language: "uk", girl: "Сон почався", boy: "Сон почався"),
               Case(language: "en", girl: "Fell Asleep", boy: "Fell Asleep")]) {
            BBSleepLogBlock.primaryWords(isAsleep: false, girl: $0)
        }
        check([Case(language: "ru", girl: "Проснулась", boy: "Проснулся"),
               Case(language: "uk", girl: "Прокинулась", boy: "Прокинувся"),
               Case(language: "en", girl: "Woke Up", boy: "Woke Up")]) {
            BBSleepLogBlock.primaryWords(isAsleep: true, girl: $0)
        }
    }

    func testTheEarlierSheetTitlesTakeTheBabysForm() {
        check([Case(language: "ru", girl: "Уснула раньше", boy: "Уснул раньше"),
               Case(language: "uk", girl: "Сон почався раніше", boy: "Сон почався раніше"),
               Case(language: "en", girl: "Fell Asleep Earlier", boy: "Fell Asleep Earlier")]) {
            SleepLogTimeSheet.title(for: .fellAsleep, girl: $0)
        }
        let sleep = SleepPiece(id: UUID(), start: Date(timeIntervalSince1970: 0), end: nil, type: .nap)
        check([Case(language: "ru", girl: "Проснулась раньше", boy: "Проснулся раньше"),
               Case(language: "uk", girl: "Прокинулась раніше", boy: "Прокинувся раніше"),
               Case(language: "en", girl: "Woke Up Earlier", boy: "Woke Up Earlier")]) {
            SleepLogTimeSheet.title(for: .wokeUp(sleep), girl: $0)
        }
    }

    func testHomesJustWokeTitleTakesTheBabysForm() {
        let schedule = SleepSchedule(wakeMinutes: 427, bedtimeMinutes: 1173, napCount: nil, hintsOn: true,
                                     wakeIsSet: true, bedtimeIsSet: true)
        let calendar = Calendar.current
        let day = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 10))!
        let woke = SleepPiece(id: UUID(), start: day.addingTimeInterval(-3600), end: day.addingTimeInterval(-600),
                              type: .nap)
        let today = SleepToday.read(pieces: [woke], rule: SleepJoinRule(schedule: schedule, correctedAgeMonths: 6),
                                    expectedNaps: 3, now: day, calendar: calendar)
        let plan = SleepDayPlan.make(row: SleepUsualTable.row(month: 6), schedule: schedule, fit: nil,
                                     facts: today.facts, now: today.nowMinutes)
        let card = SleepCard(state: .justWoke, line: nil, next: nil, weakEvidence: false, offersPutDown: false)
        let now = SleepNow(today: today, plan: plan, card: card, notice: nil, memory: SleepCardMemory())
        check([Case(language: "ru", girl: "Проснулась недавно", boy: "Проснулся недавно"),
               Case(language: "uk", girl: "Нещодавнє пробудження", boy: "Нещодавнє пробудження"),
               Case(language: "en", girl: "Woke up recently", boy: "Woke up recently")]) {
            SleepCardContent(now, schedule: schedule, girl: $0).title
        }
    }

    // MARK: The widget

    func testTheWidgetButtonTakesTheBabysForm() {
        check([Case(language: "ru", girl: "Уснула", boy: "Уснул"),
               Case(language: "uk", girl: "Сон почався", boy: "Сон почався"),
               Case(language: "en", girl: "Fell Asleep", boy: "Fell Asleep")]) {
            WidgetSleepState.fellAsleep.words(girl: $0)
        }
        check([Case(language: "ru", girl: "Проснулась", boy: "Проснулся"),
               Case(language: "uk", girl: "Прокинулась", boy: "Прокинувся"),
               Case(language: "en", girl: "Woke Up", boy: "Woke Up")]) {
            WidgetSleepState.wokeUp(UUID()).words(girl: $0)
        }
    }

    /// The per-minute timeline copies the field, so the button keeps its
    /// form past the first entry.
    func testTheWidgetTimelineKeepsTheBabysSex() {
        let entry = BabyBloomEntry(date: Date(), babyName: "", lastFeedingTime: nil, sleepStartTime: nil,
                                   lastSleepDuration: nil, todayFeedingCount: 0, isAsleep: false,
                                   nextFeedingTime: nil, girl: true)
        XCTAssertTrue(entry.timeline().entries.allSatisfy { $0.girl == true })
    }

    // MARK: The Live Activity

    func testTheLiveActivityStopTakesTheBabysForm() {
        check([Case(language: "ru", girl: "Проснулась", boy: "Проснулся"),
               Case(language: "uk", girl: "Прокинулась", boy: "Прокинувся"),
               Case(language: "en", girl: "Woke Up", boy: "Woke Up")]) {
            TimerStopButton.word(kind: .sleep, girl: $0)
        }
        // A feed's stop has no form.
        check([Case(language: "ru", girl: "Завершить", boy: "Завершить")]) {
            TimerStopButton.word(kind: .feeding, girl: $0)
        }
    }

    /// An activity started by the previous build carries no field and reads
    /// the plain word.
    func testAnActivityFromBeforeTheFieldDecodesWithNoSex() throws {
        let old = #"{"entryID":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"sleep","startTime":0}"#
        let attributes = try JSONDecoder().decode(TimerActivityAttributes.self, from: Data(old.utf8))
        XCTAssertNil(attributes.girl)
    }

    // MARK: The notification

    func testStillSleepingQuotesTheButtonInTheBabysForm() {
        check([Case(language: "ru", girl: "Не забудьте нажать «Проснулась», когда малыш проснётся.",
                    boy: "Не забудьте нажать «Проснулся», когда малыш проснётся."),
               Case(language: "uk", girl: "Не\u{00A0}забудьте торкнутися «Прокинулась», коли малюк прокинеться.",
                    boy: "Не\u{00A0}забудьте торкнутися «Прокинувся», коли малюк прокинеться."),
               Case(language: "en", girl: "Don't forget to tap “Woke Up” when your baby wakes up.",
                    boy: "Don't forget to tap “Woke Up” when your baby wakes up.")]) {
            SleepReminderSync.resolve(.gendered("notification.sleep_active_body", girl: $0))
        }
    }

    /// No baby known: the plain key, as before.
    func testNoBabyReadsThePlainWord() {
        LocalizationManager.shared.setLanguage("ru")
        XCTAssertEqual(BBSleepLogBlock.primaryWords(isAsleep: true, girl: nil), "Проснулся")
    }
}
