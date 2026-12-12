import XCTest
@testable import BabyBloom

/// "How the Plan Works": every step it names is one the plan takes, with the
/// engine's own numbers, and the guide line closes it.
final class DayPlanHowTests: XCTestCase {

    private func body(_ id: SleepPlanStep) throws -> SpokenText {
        try XCTUnwrap(DayPlanContent.howSteps(mode: .table).first { $0.id == id }).body
    }

    func testTheSheetListsEveryStepInOrderWithTheGuideLineLast() {
        let steps = DayPlanContent.howSteps(mode: .table)
        XCTAssertEqual(steps.map(\.id), SleepPlanStep.allCases.filter { $0 != .fitted })
        XCTAssertEqual(steps.last?.id, .guide)
        XCTAssertEqual(steps.last?.body.shown, "dayplan.how.guide_body".l)
        XCTAssertEqual(Set(steps.map(\.id)).subtracting([.feeding, .guide]), SleepPlanStep.engineSteps)
        for step in SleepPlanStep.allCases {
            XCTAssertNotEqual(step.titleKey.l, step.titleKey, "a text for \(step)")
            XCTAssertNotEqual(step.bodyKey.l, step.bodyKey, "a text for \(step)")
        }
    }

    /// The fitted plan names the fit after the naps and says that earlier
    /// records count within the 7 days; the table's sheet is 1.5's.
    func testTheFittedSheetHasTheFitsStepAfterTheNaps() throws {
        let fitted = DayPlanContent.howSteps(mode: .fitted)
        XCTAssertEqual(fitted.map(\.id), SleepPlanStep.allCases)
        let naps = try XCTUnwrap(fitted.firstIndex { $0.id == .naps })
        XCTAssertEqual(fitted[naps + 1].id, .fitted)
        XCTAssertEqual(fitted[naps + 1].title, "dayplan.how.fitted_title".l)
        XCTAssertEqual(fitted[naps + 1].body.shown, "dayplan.how.fitted_body".l)
        XCTAssertEqual(fitted.first { $0.id == .earlier }?.body.shown, "dayplan.how.earlier_body_fitted".l)
        let table = DayPlanContent.howSteps(mode: .table)
        XCTAssertFalse(table.contains { $0.id == .fitted })
        XCTAssertEqual(table.first { $0.id == .earlier }?.body.shown, "dayplan.how.earlier_body".l)
    }

    /// The hours, the earliest bedtime and the limits are the engine's.
    func testTheStepsNameTheEnginesOwnValues() throws {
        let records = try body(.records)
        XCTAssertTrue(records.shown.contains(SleepPlanText.clock(SleepDays.afternoonNapStartHour * 60)), records.shown)
        XCTAssertTrue(records.shown.contains(SleepPlanText.clock(SleepDays.afternoonNapEndHour * 60)), records.shown)
        XCTAssertNotEqual(records.spoken, records.shown, "VoiceOver reads the range in words")

        let bedtime = try body(.bedtime).shown
        XCTAssertTrue(bedtime.contains(SleepPlanText.clock(SleepDayRules.earliestBedtimeMinutes)), bedtime)
        XCTAssertTrue(names(bedtime, SleepDayRules.earlyBedtimeLimitMinutes), bedtime)

        let carryOver = try body(.carryOver).shown
        for number in [SleepDayRules.shortNightMaximumMinutes, SleepDayRules.carryOverFromMonth,
                       SleepDayRules.carryOverMaximumMinutes] {
            XCTAssertTrue(names(carryOver, number), "\(number) in \(carryOver)")
        }

        let approx = String(format: "dayplan.approx_fmt".l, "").trimmingCharacters(in: .whitespaces)
        let rounding = try body(.rounding)
        XCTAssertTrue(rounding.shown.contains(approx))
        XCTAssertFalse(rounding.spoken.contains(approx), "VoiceOver says the word, not the sign")
        XCTAssertTrue(names(rounding.shown, SleepPlanRounding.stepMinutes))
    }

    /// The number as a whole: "4" is not found inside "40".
    private func names(_ text: String, _ number: Int) -> Bool {
        text.range(of: "(?<![0-9])\(number)(?![0-9])", options: .regularExpression) != nil
    }

    /// The feeding step is no step of the sleep plan: it says what the
    /// forecast does, the age's interval under 3 recent feedings, their
    /// average gap from 3 on, nothing from 12 months.
    func testTheFeedingStepIsWhatTheForecastDoes() throws {
        XCTAssertFalse(SleepPlanStep.engineSteps.contains(.feeding))
        let start = try XCTUnwrap(AppClock.parse("2026-11-30T08:00:00"))
        let two = [start, start.addingTimeInterval(5400)]
        XCTAssertEqual(FeedingRhythm.interval(ageMonths: 4, recentFeedings: two), FeedingRhythm.interval(ageMonths: 4))
        let three = two + [start.addingTimeInterval(10800)]
        XCTAssertNotEqual(FeedingRhythm.interval(ageMonths: 4, recentFeedings: three),
                          FeedingRhythm.interval(ageMonths: 4))
        XCTAssertNotNil(FeedingRhythm.interval(ageMonths: 11))
        XCTAssertNil(FeedingRhythm.interval(ageMonths: 12))
    }

    /// The plan ships as sourced guidance: no text says a doctor looked at it.
    func testNoTextSaysADoctorReviewedThePlan() throws {
        // Search terms, not texts shown: a doctor named beside a review word.
        let terms: [(String, [String], [String])] = [
            ("en", ["doctor", "pediatrician", "clinician"], ["review", "approv"]),
            ("ru", ["врач", "педиатр"], ["проверен", "одобр"]),
            ("es", ["médico", "pediatra"], ["revisad", "aprobad"]),
        ]
        for (language, doctors, reviewed) in terms {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "json"))
            let strings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            for (key, value) in strings {
                guard let text = (value as? String)?.lowercased(),
                      doctors.contains(where: text.contains) else { continue }
                XCTAssertFalse(reviewed.contains(where: text.contains), "\(language) \(key)")
            }
        }
    }
}
