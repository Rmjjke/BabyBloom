import SwiftData
import XCTest
import SwiftUI
import UIKit
@testable import BabyBloom

#if targetEnvironment(simulator)
/// "Baby's energy" on the day-plan screen as VoiceOver and a UI test find it,
/// the bar moving with the clock, and its words' fit on a 320-pt phone.
@MainActor
final class BabyEnergyCardTests: XCTestCase {

    private let accessibility = HostedAccessibility()
    private let calendar = Calendar.current
    /// Inside a card on the 320-pt phone's column.
    private let cardLine: CGFloat = 320 - 2 * 16 - 2 * BBTheme.Spacing.md

    private var suite: UserDefaults!
    private var suiteName = ""
    private var container: ModelContainer!
    private var savedAfterChange: (@MainActor () -> Void)!

    override func setUp() async throws {
        suiteName = "BabyEnergyCardTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = {}
        container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
    }

    override func tearDown() async throws {
        accessibility.close()
        FitLanguage.restore()
        TimerActions.afterChange = savedAfterChange
        suite.removePersistentDomain(forName: suiteName)
        container = nil
    }

    private var today: Date { calendar.startOfDay(for: AppClock.parse("2026-11-30T12:00:00")!) }
    private func at(_ day: Int, _ minutes: Int) -> Date {
        calendar.date(byAdding: .minute, value: minutes, to: calendar.date(byAdding: .day, value: day, to: today)!)!
    }

    /// A six-month-old awake after the table's first nap, read `after` minutes
    /// past its end.
    private func now(after: Int) -> SleepNow {
        let month = 6
        let row = SleepUsualTable.row(month: month)!  // six months is inside the table
        let schedule = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: nil,
                                             hintsOn: nil, correctedAgeMonths: month)
        let plan = SleepBasePlan.make(row: row, schedule: schedule)
        let nap = plan.naps[0]
        let pieces = [SleepPiece(start: at(-1, row.defaultBedtime), end: at(0, plan.wakeMinutes), type: .night),
                      SleepPiece(start: at(0, nap.start), end: at(0, nap.end), type: .nap)]
        let rule = SleepJoinRule(schedule: schedule, correctedAgeMonths: month)
        let sleepToday = SleepToday.read(pieces: pieces, earliest: pieces.first, rule: rule,
                                         expectedNaps: plan.napCount, now: at(0, nap.end + after), calendar: calendar)
        return SleepNow.read(today: sleepToday, row: row, schedule: schedule, fit: nil, scheduleCheckDue: false,
                             newAge: nil, dismissed: [], memory: SleepCardMemory())
    }

    private func zones(_ energy: DayPlanEnergy?) -> DayPlanEnergy.Zones? {
        guard case .zones(let zones)? = energy?.body else { return nil }
        return zones
    }

    // MARK: - VoiceOver and UI tests

    /// The zone's words are one element, the bar another with its label and
    /// value; neither is a button.
    func testTheZoneAndTheBarAreOneElementEachAndNoButton() throws {
        FitLanguage.real(.en).apply()
        let energy = try XCTUnwrap(DayPlanEnergy(now(after: 5)))
        let zones = try XCTUnwrap(zones(energy), "awake in a planned window")
        let root = try accessibility.host(DayPlanEnergyCard(energy: energy).frame(width: cardLine),
                                          size: CGSize(width: 320, height: 400))
        let elements = accessibility.elements(root, automation: true)
        let zone = try XCTUnwrap(elements.first { $0.identifier == "dayplan.energy.zone" })
        let bar = try XCTUnwrap(elements.first { $0.identifier == "dayplan.energy.bar" })
        XCTAssertEqual(zone.label, "\(zones.name), \(zones.until.spoken), \(zones.line)")
        XCTAssertEqual(bar.label, "energy.a11y.bar".l)
        XCTAssertEqual(bar.value, zones.barValue)
        XCTAssertTrue(bar.value.hasSuffix(String(format: "energy.a11y.now_fmt".l, zones.name)), bar.value)
        XCTAssertEqual(zones.minutes.count, 3)
        for element in elements {
            XCTAssertFalse(element.traits.contains(.button), "\(element)")
        }
    }

    /// A sleep and a window past its end: one line each, with its identifier.
    func testASleepAndAPastWindowShowOneLine() throws {
        FitLanguage.real(.en).apply()
        for (reading, id, key) in [(BabyEnergy.Reading.sleeping, "dayplan.energy.sleeping", "energy.sleeping_line"),
                                   (.past, "dayplan.energy.past", "energy.past_line")] {
            let root = try accessibility.host(DayPlanEnergyCard(energy: DayPlanEnergy(reading)).frame(width: cardLine),
                                              size: CGSize(width: 320, height: 200))
            let elements = accessibility.elements(root, automation: true)
            XCTAssertEqual(elements.map(\.identifier), [id])
            XCTAssertEqual(elements.first?.label, key.l)
            accessibility.close()
        }
    }

    /// Home's model re-read on the minute, as the screen's tick does it, over
    /// one store: 25 minutes on, more is lived, the tick moved and the zone
    /// changed, in the words and the bar's value.
    func testTheBarMovesWithTheClockOverOneStore() throws {
        FitLanguage.real(.en).apply()
        let noon = try XCTUnwrap(AppClock.parse("2026-11-30T12:20:00"))
        SeedScenario.dayOnPlan.seedDayPlan(into: container.mainContext, now: noon)
        let (context, settings) = (container.mainContext, SleepPlanDeviceSettings(defaults: suite))
        let home = HomeSleepModel(settings: settings, context: { context },
                                  storePutDown: { settings.setPutDown($0) })
        home.refresh(now: noon)
        // Five minutes into the window, then 25 minutes on: past calm start, which is at most 30.
        let first = try XCTUnwrap(home.reading.flatMap { BabyEnergy.read($0.now) })
        guard case .zones(let window) = first else { return XCTFail("awake in a planned window at 12:20: \(first)") }
        let start = calendar.startOfDay(for: noon)
        let early = start.addingTimeInterval(TimeInterval((window.window.start + 5) * 60))
        _ = home.refreshByItself(now: early)
        let before = try XCTUnwrap(zones(home.reading.flatMap { DayPlanEnergy($0.now) }), "the early reading")
        _ = home.refreshByItself(now: early.addingTimeInterval(25 * 60))
        let after = try XCTUnwrap(zones(home.reading.flatMap { DayPlanEnergy($0.now) }), "the later reading")
        XCTAssertEqual(before.lived, 5)
        XCTAssertEqual(after.lived - before.lived, 25)
        XCTAssertEqual(before.minutes, after.minutes, "one window")
        XCTAssertEqual(before.zone, .calm)
        XCTAssertNotEqual(after.zone, .calm)
        XCTAssertNotEqual(before.barValue, after.barValue)
        let frames = BBEnergyBar.frames(before.minutes, width: 256)
        XCTAssertLessThan(BBEnergyBar.x(before.lived, zones: before.minutes, frames: frames),
                          BBEnergyBar.x(after.lived, zones: after.minutes, frames: frames))
    }

    /// The pure reading moves the same way: calm start at 5 minutes, play at 30.
    func testTheReadingMovesWithTheMinute() throws {
        FitLanguage.real(.en).apply()
        let early = try XCTUnwrap(zones(DayPlanEnergy(now(after: 5))), "awake in a planned window")
        let later = try XCTUnwrap(zones(DayPlanEnergy(now(after: 30))), "awake in a planned window")
        XCTAssertEqual(later.lived - early.lived, 25)
        XCTAssertEqual(early.zone, .calm)
        XCTAssertEqual(later.zone, .play)
    }

    /// The bar's zones keep their order and gaps, none under 16 pt, inside
    /// the width; now at the window's ends sits at the bar's ends.
    func testTheBarsZonesFitTheirWidth() {
        for minutes in [[30, 90, 30], [10, 20, 15], [8, 12], [10, 34], [1, 200, 1]] {
            for width: CGFloat in [256, 376, 600] {
                let frames = BBEnergyBar.frames(minutes, width: width)
                XCTAssertEqual(frames.count, minutes.count)
                XCTAssertEqual(frames.first?.lowerBound ?? -1, 0, accuracy: 0.01)
                XCTAssertEqual(frames.last?.upperBound ?? -1, width, accuracy: 0.01, "\(minutes) \(width)")
                for (a, b) in zip(frames, frames.dropFirst()) {
                    XCTAssertEqual(b.lowerBound - a.upperBound, BBEnergyBar.gap, accuracy: 0.01)
                }
                XCTAssertTrue(frames.allSatisfy { $0.upperBound - $0.lowerBound >= BBEnergyBar.minimum - 0.01 },
                              "\(minutes) \(width) \(frames)")
                XCTAssertEqual(BBEnergyBar.x(0, zones: minutes, frames: frames), 0, accuracy: 0.01)
                XCTAssertEqual(BBEnergyBar.x(minutes.reduce(0, +), zones: minutes, frames: frames), width,
                               accuracy: 0.01)
            }
        }
    }

    // MARK: - Fit

    /// Every word of the zone names, "Until" and the lines fits the card's
    /// line at Large on a 320-pt phone, in every language: they wrap, never cut.
    func testEveryWordIsWhole() throws {
        let current = UIApplication.shared.preferredContentSizeCategory
        try XCTSkipUnless(current == .large, "the case is measured at Large; the device is at \(current.rawValue)")
        // The section header and the zone name are both the type scale's title3.
        let title = BBTheme.Typography.scaled(18, relativeTo: .headline, weight: .semibold, design: .default)
        let text = BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
        var misses: [String] = []
        for language in FitLanguage.all {
            language.apply()
            var texts: [(String, Font, CGFloat)] = [("energy.title".l, title, cardLine + 2 * BBTheme.Spacing.md),
                                                    ("energy.sleeping_line".l, text, cardLine),
                                                    ("energy.past_line".l, text, cardLine),
                                                    (String(format: "energy.until_fmt".l, "≈ 12:55 PM"), text, cardLine)]
            for zone in [BabyEnergy.Zone.calm, .play, .windDown] {
                texts.append((DayPlanEnergy.name(zone), title, cardLine))
                texts.append(("energy.zone.\(zone.rawValue)_line".l, text, cardLine))
            }
            for (string, font, room) in texts {
                let widest = FitMeasure.widestUnit(string, font: font)
                if widest > room { misses.append("\(language) \(string): \(widest) in \(room)") }
            }
        }
        XCTAssertEqual(misses, [])
    }
}
#endif
