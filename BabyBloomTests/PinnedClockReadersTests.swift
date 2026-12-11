import XCTest
import SwiftData
@testable import BabyBloom

/// The readers a `-BBNow` run reads through: each takes the moment it is given,
/// so a pinned day years away from the real one still shows its own records.
@MainActor
final class PinnedClockReadersTests: XCTestCase {

    private let calendar = Calendar.current

    override func setUp() {
        super.setUp()
        LocalizationManager.shared.setLanguage(.en)
    }

    private func moment(_ raw: String) throws -> Date {
        try XCTUnwrap(AppClock.parse(raw))
    }

    // MARK: Today's lists (Home, Feeding, Diapers)

    func testTodayIsTheDayOfTheGivenMomentNotOfTheRealClock() throws {
        let now = try moment("2020-01-15T10:00:00")
        let dates = try ["2020-01-14T23:59:00", "2020-01-15T00:00:00", "2020-01-15T09:59:00",
                         "2020-01-16T00:00:00"].map(moment)
        XCTAssertEqual(AppClock.today(dates, date: { $0 }, now: now), Array(dates[1...2]))
        XCTAssertTrue(AppClock.today([Date()], date: { $0 }, now: now).isEmpty,
                      "a record on the real day is not on the pinned one")
    }

    // MARK: The export

    func testTheExportIsDatedAndAveragedOnTheMomentItIsGiven() throws {
        let now = try moment("2020-01-15T10:00:00")
        let feeds = try ["2020-01-12T09:00:00", "2020-01-12T13:00:00", "2020-01-13T09:00:00"].map { raw in
            let feed = FeedingEntry(startTime: try moment(raw), type: .formula)
            feed.endTime = feed.startTime.addingTimeInterval(900)
            return feed
        }
        let html = ExportGenerator.buildHTML(baby: nil, feedings: feeds, sleeps: [], diapers: [], growths: [],
                                             events: [], categories: [.feeding], range: .week, now: now)
        let day = ExportGenerator.documentFormatter { $0.dateStyle = .medium; $0.timeStyle = .none }
        XCTAssertTrue(html.contains(day.string(from: now)), "the printed date is the given moment's")
        XCTAssertFalse(html.contains(day.string(from: Date())), "the real day is printed nowhere")
        // A week back from the real clock holds none of these feeds, so it
        // would print no average at all.
        XCTAssertTrue(html.contains(WeeklyFormat.perDay(1.5)), "3 feeds over 2 days of the given week")
        XCTAssertEqual(ExportDateRange.week.startDate(now: now), calendar.date(byAdding: .day, value: -7, to: now))
    }

    // MARK: The age seeds

    /// Kept into the next day, a sleep left running on the eve reads as
    /// 24 hours asleep: the age seeds write only finished records.
    func testAnAgeSeedLeavesNoSleepRunningAtAnyHourOfItsDay() throws {
        let eves: [SeedScenario] = [.age3m, .age4m, .age6m, .age12m, .age18m, .age24m]
        for scenario in eves {
            for minutes in stride(from: 0, through: 23 * 60 + 30, by: 30) {
                let context = try freshContext()
                let now = try moment(String(format: "2026-11-30T%02d:%02d:00", minutes / 60, minutes % 60))
                scenario.seedDayPlan(into: context, now: now)
                let sleeps = try context.fetch(FetchDescriptor<SleepEntry>())
                XCTAssertFalse(sleeps.isEmpty, "\(scenario) at \(minutes / 60):\(minutes % 60)")
                XCTAssertTrue(sleeps.allSatisfy { $0.endTime != nil && $0.endTime! <= now },
                              "\(scenario) at \(minutes / 60):\(minutes % 60) leaves a sleep running")
            }
        }
    }

    func testAnAgeSeedStandsOnTheEveOfItsMonth() throws {
        let context = try freshContext()
        let now = try moment("2026-11-30T10:00:00")
        SeedScenario.age12m.seedDayPlan(into: context, now: now)
        let baby = try XCTUnwrap(context.fetch(FetchDescriptor<Baby>()).first)
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        XCTAssertEqual(Baby.months(from: baby.birthDate, to: now), 11)
        XCTAssertEqual(Baby.months(from: baby.birthDate, to: tomorrow), 12)
    }

    // MARK: No bare clock comes back

    func testTheReadersAPinMovesReadNoRealClock() throws {
        let files = [
            "BabyBloom/Features/Dashboard/DashboardView.swift",
            "BabyBloom/Features/Feeding/FeedingView.swift",
            "BabyBloom/Features/Diaper/DiaperView.swift",
            "BabyBloom/Features/Export/ExportView.swift",
            "BabyBloom/Features/Export/ExportGenerator.swift",
            "BabyBloom/Features/Onboarding/OnboardingView.swift",
            "BabyBloom/Features/Onboarding/Pages/BirthPage.swift",
            "BabyBloom/Features/Onboarding/OnboardingGrowthPreview.swift",
            "BabyBloom/Features/Growth/GrowthView.swift",
            "BabyBloom/Features/Events/EventsView.swift",
            "BabyBloom/Features/DoctorReport/VisitDetailSheet.swift",
            "BabyBloom/Services/LiveActivity/LiveActivitySync.swift",
            "BabyBloom/Core/Models/FeedingEntry.swift",
            "BabyBloom/Core/Growth/WeightMeasurement.swift",
            "BabyBloom/Core/Growth/NewbornWeightLoss.swift",
            "BabyBloom/Core/Growth/BirthDateChange.swift",
            "BabyBloom/Core/Growth/FeedingAdequacy.swift",
            "BabyBloom/Core/Review/ReviewPromptPolicy.swift",
        ]
        for file in files {
            let lines = try DayPlanTestHooksTests.realClockReadings(in: file)
            XCTAssertTrue(lines.isEmpty, "\(file) reads the real clock on lines \(lines)")
        }
    }

    private func freshContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        containers.append(container)
        return container.mainContext
    }

    /// A context does not keep its container alive.
    private var containers: [ModelContainer] = []
}
