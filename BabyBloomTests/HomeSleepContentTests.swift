import XCTest
@testable import BabyBloom

/// The words and values the Home card and its notice show for what the
/// engines return. Texts are compared by their keys, so a change of wording
/// does not touch these tests.
final class HomeSleepContentTests: XCTestCase {

    private static let calendar = Calendar.current
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        let base = Self.calendar.date(byAdding: .day, value: day, to: Self.today)!
        return Self.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: base)!
    }

    private let schedule = SleepSchedule(wakeMinutes: 427, bedtimeMinutes: 1173, napCount: nil, hintsOn: true,
                                         wakeIsSet: true, bedtimeIsSet: true)
    private let lastNightID = UUID()

    /// The last sleep of a six-month-old: 19:32 to 07:04.
    private var woke: SleepPiece {
        SleepPiece(id: lastNightID, start: moment(-1, 1172), end: moment(0, 424), type: .night)
    }

    private func now(_ card: SleepCard, pieces: [SleepPiece]? = nil, at minute: Int = 600) -> SleepNow {
        let row = SleepUsualTable.row(month: 6)
        let today = SleepToday.read(pieces: pieces ?? [woke],
                                    rule: SleepJoinRule(schedule: schedule, correctedAgeMonths: 6), expectedNaps: 3,
                                    now: moment(0, minute), calendar: Self.calendar)
        return SleepNow(today: today,
                        plan: SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: today.facts, now: today.nowMinutes),
                        card: card, notice: nil, memory: SleepCardMemory())
    }

    private func content(_ state: SleepCard.State, line: SleepCard.Line? = nil,
                         next: SleepDayPlan.NextSleep? = nil, soft: Bool = false,
                         putDown: Bool = false) -> SleepCardContent {
        SleepCardContent(now(SleepCard(state: state, line: line, next: next, weakEvidence: soft,
                                       offersPutDown: putDown)), schedule: schedule)
    }

    private func filled(_ key: String, _ value: SpokenText) -> SpokenText {
        SpokenText(ReportFormat.sentence(key.l, value: value.shown),
                   spoken: ReportFormat.sentence(key.l, value: value.spoken))
    }

    private static let nap = SleepDayPlan.NextSleep.nap(startMinutes: 773, overdue: false)
    private static let bedtime = SleepDayPlan.NextSleep.night(bedtimeMinutes: 1173)

    // MARK: The card

    func testEachStateHasItsLayoutTitleAndAction() {
        let add = SleepCardContent.Action.addSleep
        let expected: [(SleepCard.State, SleepCardContent.Layout, String, SleepCardContent.Action?)] = [
            (.sleepRunning, .asleep, "status.sleeping_now", nil),
            (.toppingUp, .asleep, "nextsleep.night_continues", nil),
            (.nightWaking, .settle, "nextsleep.night_awake", nil),
            (.earlyMorning, .settle, "nextsleep.early_wake", nil),
            (.seemsNotLogged, .settle, "nextsleep.sleep_missing", add(.nap)),
            (.timeToSleep, .next, "nextsleep.time_to_sleep", nil),
            (.justWoke, .next, "nextsleep.woke_recently", nil),
            (.soon, .next, "nextsleep.sleep_soon", nil),
            (.nextSleep, .next, "nextsleep.next_sleep", nil),
            (.gettingAcquainted, .next, "nextsleep.first_day", nil),
            (.empty, .empty, "nextsleep.next_sleep", add(.nap)),
            (.dayNotStarted, .settle, "nextsleep.day_not_started", .changeToNight(woke.id)),
            (.nightNotLogged, .settle, "nextsleep.night_missing", add(.night)),
            (.nightOnly, .next, "sleep.type.night", nil),
        ]
        XCTAssertEqual(Set(expected.map(\.0)), Set(SleepCard.State.allCases))
        for (state, layout, title, action) in expected {
            let content = content(state, next: Self.nap)
            XCTAssertEqual(content.layout, layout, "\(state)")
            XCTAssertEqual(content.title, title.l, "\(state)")
            XCTAssertEqual(content.action, action, "\(state)")
            let showsTime = layout == .next || layout == .empty
            XCTAssertEqual(content.hero != nil, showsTime, "\(state)")
        }
    }

    func testTheLargeTimeIsPlannedAndNamesWhatItIs() {
        for state in [SleepCard.State.timeToSleep, .justWoke, .soon, .nextSleep, .empty] {
            XCTAssertEqual(content(state, next: Self.nap).hero,
                           .init(label: "nextsleep.planned_nap".l, value: SleepPlanText.plannedTime(773)), "\(state)")
            XCTAssertEqual(content(state, next: Self.bedtime).hero,
                           .init(label: "nextsleep.planned_bedtime".l, value: SleepPlanText.plannedTime(1173)),
                           "\(state)")
        }
        XCTAssertEqual(content(.gettingAcquainted, next: Self.nap).hero?.label, "nextsleep.next_sleep".l)
        XCTAssertEqual(content(.nightOnly, next: Self.bedtime).hero?.label, "nextsleep.planned_bedtime".l)
    }

    func testTheTimeLine() {
        for state in [SleepCard.State.justWoke, .soon, .nextSleep] {
            XCTAssertEqual(content(state, line: .inMinutes(40), next: Self.nap).line,
                           filled("nextsleep.in_amount_fmt", SleepPlanText.plannedLength(40)), "\(state)")
        }
        XCTAssertEqual(content(.nextSleep, line: .soon, next: Self.nap).line, SpokenText("nextsleep.soon".l))
        XCTAssertEqual(content(.timeToSleep, line: .pastPlan(15), next: Self.nap).line,
                       filled("nextsleep.after_planned_fmt", SleepPlanText.plannedLength(15)))
        XCTAssertNil(content(.timeToSleep, next: Self.nap).line)
        // The first day says what it is instead of the time it still has.
        XCTAssertEqual(content(.gettingAcquainted, line: .inMinutes(40), next: Self.nap).line,
                       SpokenText("nextsleep.first_day_body".l))
    }

    func testPutDownNowFollowsTheEnginesMark() {
        let offered = content(.timeToSleep, line: .pastPlan(15), next: Self.nap, putDown: true)
        XCTAssertEqual(offered.action, .putDown)
        XCTAssertEqual(offered.action?.explanation, "nextsleep.put_down_now_body".l)
        XCTAssertNil(content(.timeToSleep, line: .pastPlan(15), next: Self.nap).action)
        for other in [SleepCardContent.Action.addSleep(.nap), .changeToNight(UUID())] {
            XCTAssertNil(other.explanation)
        }
    }

    /// Only two states have softer words; the softer "time to sleep" has no
    /// line, and keeps the button the engine offers.
    func testTheSofterWords() {
        let time = content(.timeToSleep, line: .pastPlan(15), next: Self.nap, soft: true, putDown: true)
        XCTAssertEqual(time.title, "nextsleep.time_to_sleep_soft".l)
        XCTAssertEqual(time.hero?.label, "nextsleep.in_plan_soft".l)
        XCTAssertNil(time.line)
        XCTAssertEqual(time.action, .putDown)
        let soon = content(.soon, line: .inMinutes(20), next: Self.nap, soft: true)
        XCTAssertEqual(soon.title, "nextsleep.sleep_soon_soft".l)
        XCTAssertEqual(soon.hero?.label, "nextsleep.planned_nap".l)
        for state in SleepCard.State.allCases where state != .timeToSleep && state != .soon {
            XCTAssertEqual(content(state, next: Self.nap, soft: true), content(state, next: Self.nap), "\(state)")
        }
    }

    func testLoggedAndScheduleTimesAreExact() {
        let end = SpokenText(SleepPlanText.clock(424))
        XCTAssertEqual(content(.nightWaking).rows, [.init(label: "nextsleep.row_woke_up".l, value: end)])
        XCTAssertEqual(content(.earlyMorning).rows, [
            .init(label: "nextsleep.row_woke_up".l, value: end),
            .init(label: "dayplan.row_in_schedule".l, value: SpokenText(SleepPlanText.clock(427))),
        ])
        XCTAssertNil(content(.earlyMorning).line)
        XCTAssertEqual(content(.seemsNotLogged).rows, [.init(label: "nextsleep.row_last_wake".l, value: end)])
        XCTAssertEqual(content(.dayNotStarted).rows, [
            .init(label: "nextsleep.row_last_sleep".l,
                  value: SleepPlanText.clockRange(from: moment(-1, 1172), to: moment(0, 424))),
        ])
        for state in SleepCard.State.allCases
        where ![.nightWaking, .earlyMorning, .seemsNotLogged, .dayNotStarted].contains(state) {
            XCTAssertEqual(content(state, next: Self.nap).rows, [], "\(state)")
        }
    }

    /// The line of a running sleep is the plan's: an end, then how much
    /// longer, and none where the plan gives it no end.
    func testARunningSleepsLine() throws {
        let card = SleepCard(state: .sleepRunning, line: nil, next: nil, weakEvidence: false, offersPutDown: false)
        let running = [woke, SleepPiece(start: moment(0, 570), end: nil, type: .nap)]
        let early = now(card, pieces: running, at: 580)
        guard case .plannedEnd(let end)? = early.figures.asleep else { return XCTFail("the nap has an end") }
        XCTAssertEqual(SleepCardContent(early, schedule: schedule).line,
                       filled("nextsleep.planned_end_fmt", SleepPlanText.plannedTime(end)))

        let late = now(card, pieces: running, at: end + 20)
        XCTAssertEqual(late.figures.asleep, .longerBy(minutes: 20))
        XCTAssertEqual(SleepCardContent(late, schedule: schedule).line,
                       filled("nextsleep.longer_fmt", SleepPlanText.plannedLength(20)))

        let night = now(card, pieces: [SleepPiece(start: moment(0, 60), end: nil, type: .night)], at: 180)
        XCTAssertNil(SleepCardContent(night, schedule: schedule).line)
    }

    // MARK: The first day past its time

    private static let overdueNap = SleepDayPlan.NextSleep.nap(startMinutes: 773, overdue: true)

    /// The first day keeps its title, hero label and planned time; only the
    /// line becomes "time to sleep"'s, so a passed time never reads as ahead.
    func testTheFirstDayPastItsTimeSaysHowLate() {
        for next in [Self.overdueNap, Self.bedtime] {
            let past = content(.gettingAcquainted, line: .pastPlan(20), next: next)
            let line = filled("nextsleep.after_planned_fmt", SleepPlanText.plannedLength(20))
            XCTAssertEqual(past.line, line, "\(next)")
            XCTAssertEqual(past.line?.spoken, line.spoken, "VoiceOver reads the same line: \(next)")
            XCTAssertEqual(past.line, content(.timeToSleep, line: .pastPlan(20), next: next).line, "\(next)")
            XCTAssertEqual(past.title, "nextsleep.first_day".l)
            XCTAssertEqual(past.layout, .next)
            XCTAssertEqual(past.hero, content(.gettingAcquainted, next: next).hero, "the planned time stays: \(next)")
            XCTAssertEqual(past.hero?.label, "nextsleep.next_sleep".l)
        }
    }

    /// Nothing logged and the planned time passed: the time is named as the
    /// plan's, under any words, with no amount; the line and Add Sleep stay.
    func testTheEmptyCardPastItsTimeNamesItAsThePlans() {
        let times: [(SleepDayPlan.NextSleep, Int)] = [(Self.overdueNap, 773), (Self.bedtime, 1173)]
        for soft in [false, true] {
            for (next, time) in times {
                let past = content(.empty, line: .pastPlan(20), next: next, soft: soft)
                XCTAssertEqual(past.title, "nextsleep.next_sleep".l)
                XCTAssertEqual(past.hero, .init(label: "nextsleep.in_plan_soft".l, value: SleepPlanText.plannedTime(time)),
                               "\(next), soft \(soft)")
                XCTAssertEqual(past.line, SpokenText("nextsleep.log_wake_body".l), "\(next), soft \(soft)")
                XCTAssertEqual(past.action, .addSleep(.nap))
            }
        }
        XCTAssertEqual(content(.empty, next: Self.bedtime).hero?.label, "nextsleep.planned_bedtime".l, "before the time")
        XCTAssertEqual(content(.empty, next: Self.nap).hero?.label, "nextsleep.planned_nap".l, "before the time")
    }

    /// Softer: the time is named as the plan's, the explanation stays and no
    /// amount is shown.
    func testTheSofterFirstDayPastItsTimeShowsNoAmount() {
        let times: [(SleepDayPlan.NextSleep, Int)] = [(Self.overdueNap, 773), (Self.bedtime, 1173)]
        for (next, time) in times {
            let past = content(.gettingAcquainted, line: .pastPlan(20), next: next, soft: true)
            XCTAssertEqual(past.title, "nextsleep.first_day".l)
            XCTAssertEqual(past.hero, .init(label: "nextsleep.in_plan_soft".l, value: SleepPlanText.plannedTime(time)),
                           "\(next)")
            XCTAssertEqual(past.line, SpokenText("nextsleep.first_day_body".l), "\(next)")
        }
    }

    /// The first logged day of a baby `month` old: one nap, 09:30 to 10:45.
    private func firstDay(at minute: Int, month: Int) -> SleepNow {
        let row = SleepUsualTable.row(month: month)
        let naps = row.map { SleepBasePlan.make(row: $0, schedule: schedule).napCount } ?? 0
        let today = SleepToday.read(pieces: [SleepPiece(start: moment(0, 570), end: moment(0, 645), type: .nap)],
                                    rule: SleepJoinRule(schedule: schedule, correctedAgeMonths: month),
                                    expectedNaps: naps, now: moment(0, minute), calendar: Self.calendar)
        return SleepNow.read(today: today, row: row, schedule: schedule, fit: nil, scheduleCheckDue: false, newAge: nil,
                             dismissed: [], memory: SleepCardMemory())
    }

    /// Read from the records: under 5 minutes past, the card is as it was; from
    /// 5 on, its line changes, and the plan screen's "Now" shows the same one.
    func testTheFirstDaysLineFromTheRecords() throws {
        for (month, soft) in [(6, false), (3, true)] {
            guard case .nap(let start, false)? = firstDay(at: 650, month: month).card.next else {
                XCTFail("a nap is planned after the first one at \(month) months")
                continue
            }
            let early = firstDay(at: start + 4, month: month)
            XCTAssertEqual(early.card.state, .gettingAcquainted, "\(month)")
            XCTAssertEqual(early.card.next, .nap(startMinutes: start, overdue: true), "\(month)")
            XCTAssertNil(early.card.line, "\(month)")
            let asBefore = SleepCardContent(early, schedule: schedule)
            XCTAssertEqual(asBefore.hero?.label, "nextsleep.next_sleep".l, "\(month)")
            XCTAssertEqual(asBefore.line, SpokenText("nextsleep.first_day_body".l), "\(month)")

            let late = firstDay(at: start + 10, month: month)
            XCTAssertEqual(late.card.state, .gettingAcquainted, "\(month)")
            XCTAssertEqual(late.card.weakEvidence, soft, "\(month)")
            let card = SleepCardContent(late, schedule: schedule)
            XCTAssertNil(card.action, "no Put Down Now on a first day: \(month)")
            XCTAssertEqual(card.hero?.label, (soft ? "nextsleep.in_plan_soft" : "nextsleep.next_sleep").l, "\(month)")
            XCTAssertEqual(card.line, soft ? SpokenText("nextsleep.first_day_body".l)
                                           : filled("nextsleep.after_planned_fmt", SleepPlanText.plannedLength(10)),
                           "\(month)")

            let screen = DayPlanContent(SleepPlanList(late, summary: nil), card: card)
            let line = try XCTUnwrap(card.line)
            XCTAssertEqual(screen.top?.parts.last, .text(line), "\(month)")
        }
    }

    // MARK: The notice

    private let age = SleepNoticeContent.Age(month: 7, isCorrected: false)

    private func notice(_ notice: SleepNotice, soft: Bool = false, age: SleepNoticeContent.Age? = nil,
                        naps: Int? = nil) -> SleepNoticeContent {
        var schedule = schedule
        schedule.napCount = naps
        let plan = SleepDayPlan.make(row: SleepUsualTable.row(month: 6), schedule: schedule,
                                     fit: nil, facts: .init(wakeMinutes: 427), now: 480)
        return SleepNoticeContent(notice: notice, plan: plan, schedule: schedule, age: age ?? self.age,
                                  weakEvidence: soft)
    }

    private func hint(_ hint: SleepHint, soft: Bool = false, naps: Int? = nil) -> SleepNoticeContent {
        notice(.hint(hint), soft: soft, naps: naps)
    }

    private func row(_ label: String, _ value: SpokenText) -> SleepNoticeContent.Row {
        .init(label: label.l, value: .figure(value))
    }

    private func exact(_ label: String, _ value: String) -> SleepNoticeContent.Row { row(label, SpokenText(value)) }

    /// Exact both ways, with a move where a bedtime fits and the schedule
    /// screen where none does; nothing but a schedule that fits closes it.
    func testTheFitNotice() {
        let short = notice(.scheduleMisfit(SleepScheduleMisfit(
            neededDayMinutes: 733, scheduledDayMinutes: 700, direction: .dayTooShort, fixBedtimeMinutes: 1207)))
        XCTAssertEqual(short.id, "fit")
        XCTAssertEqual(short.title, "schedule.fit_title".l)
        XCTAssertEqual(short.texts, ["schedule.fit_more".l])
        XCTAssertEqual(short.rows, [exact("schedule.fit_row_plan", DurationText.minutes(733)),
                                    exact("schedule.fit_row_schedule", DurationText.minutes(700)),
                                    exact("dayplan.row_difference", DurationText.minutes(33))])
        XCTAssertEqual(short.action, .moveBedtime(1207))
        XCTAssertEqual(short.action?.title,
                       ReportFormat.sentence("schedule.move_bedtime_fmt".l, value: SleepPlanText.clock(1207)))
        XCTAssertNil(short.control)

        let long = notice(.scheduleMisfit(SleepScheduleMisfit(
            neededDayMinutes: 700, scheduledDayMinutes: 733, direction: .dayTooLong, fixBedtimeMinutes: nil)))
        XCTAssertEqual(long.texts, ["schedule.fit_less".l])
        XCTAssertEqual(long.action, .openSchedule)
    }

    func testTheScheduleAndMissingSleepsNoticesNameWhatTheyClose() {
        let check = notice(.checkSchedule)
        XCTAssertEqual(check.rows, [exact("schedule.wake", SleepPlanText.clock(427)),
                                    exact("schedule.bedtime", SleepPlanText.clock(1173))])
        XCTAssertEqual(check.action, .openSchedule)
        XCTAssertEqual(check.control, .close(label: "notice.a11y_schedule_close".l))
        let missing = notice(.addSleeps)
        XCTAssertEqual(missing.texts, ["notice.missing_body".l])
        XCTAssertEqual(missing.action, .addSleep)
        XCTAssertEqual(missing.control, .close(label: "notice.a11y_missing_close".l))
    }

    /// Words and a close only: nothing to do about it here.
    func testTheEndOfPremiumNoticeHasNoAction() {
        let lapse = notice(.lapse)
        XCTAssertEqual(lapse.id, "lapse")
        XCTAssertEqual(lapse.title, "notice.lapse_title".l)
        XCTAssertEqual(lapse.texts, ["notice.lapse_body".l])
        XCTAssertEqual(lapse.rows, [])
        XCTAssertNil(lapse.action)
        XCTAssertEqual(lapse.control, .close(label: "notice.lapse_a11y_close".l))
    }

    private func step(_ month: Int, from before: SleepNewAge.Summary, to now: SleepNewAge.Summary,
                      move: Int? = nil) -> SleepNotice {
        .newAge(SleepNewAge(month: month, before: before, now: now, changed: before != now, moveBedtimeTo: move))
    }

    private func change(_ label: String, _ before: SpokenText, _ now: SpokenText) -> SleepNoticeContent.Row {
        .init(label: label.l,
              value: .change(before: ReportFormat.sentence("newage.before_fmt".l, value: before.shown),
                             now: ReportFormat.sentence("newage.now_fmt".l, value: now.shown),
                             spoken: ReportFormat.sentence("newage.a11y_change_fmt".l,
                                                           values: [label.l, before.spoken, now.spoken])))
    }

    func testANewAgeHasOneRowPerChangedValue() {
        let before = SleepNewAge.Summary(napCount: 1, daySleepMinutes: 150, longestWindowMinutes: 300)
        let all = notice(step(12, from: before,
                              to: .init(napCount: 0, daySleepMinutes: 120, longestWindowMinutes: 330)))
        XCTAssertEqual(all.title, "newage.changed_title".l)
        XCTAssertEqual(all.rows, [
            change("schedule.naps", SpokenText("1"), SpokenText("schedule.naps_none".l)),
            change("newage.row_day_sleep", SleepPlanText.plannedLength(150), SleepPlanText.plannedLength(120)),
            change("newage.row_longest_awake", SleepPlanText.plannedLength(300), SleepPlanText.plannedLength(330)),
        ])
        XCTAssertNil(all.action)
        XCTAssertEqual(all.control, .close(label: "newage.a11y_close".l))

        let one = notice(step(12, from: before,
                              to: .init(napCount: 1, daySleepMinutes: 150, longestWindowMinutes: 330)))
        XCTAssertEqual(one.rows.map(\.label), ["newage.row_longest_awake".l])

        let same = notice(step(12, from: before, to: before, move: 1207))
        XCTAssertEqual(same.title, "newage.same_title".l)
        XCTAssertEqual(same.rows, [])
        XCTAssertEqual(same.action, .moveBedtime(1207))
    }

    /// The age is the one the new plan was made for; the softer words are
    /// the three-month message's alone.
    func testANewAgeNamesThePlansAgeAndSoftensAtThreeMonths() {
        let before = SleepNewAge.Summary(napCount: 4, daySleepMinutes: 270, longestWindowMinutes: 90)
        let after = SleepNewAge.Summary(napCount: 4, daySleepMinutes: 240, longestWindowMinutes: 105)
        func ageLine(_ key: String, _ month: Int) -> String {
            String(format: key.l, PluralFamily.ageMonths.text(month))
        }
        let three = notice(step(3, from: before, to: after), soft: true, age: .init(month: 3, isCorrected: true))
        XCTAssertEqual(three.title, "newage.changed_title_soft".l)
        XCTAssertEqual(three.texts, [ageLine("growth.corrected_age_fmt", 3), "newage.changed_body_soft".l])
        let four = notice(step(4, from: before, to: after), age: .init(month: 5, isCorrected: false))
        XCTAssertEqual(four.title, "newage.changed_title".l)
        XCTAssertEqual(four.texts, [ageLine("newage.age_fmt", 5)])
        let same = notice(step(3, from: before, to: before), soft: true)
        XCTAssertEqual(same.title, "newage.same_title".l)
        XCTAssertEqual(same.texts, [ageLine("newage.age_fmt", 7)])
    }

    private func early(_ applied: Bool) -> SleepHint {
        .earlyBedtime(.init(reason: .longWindow, bedtimeMinutes: 1148, applied: applied))
    }

    /// Moved: the plan has the earlier bedtime. Offered: it has not, so the
    /// row does not say "in the plan".
    func testAnEarlierBedtimeIsToldAsMovedOrAsOffered() {
        let time = SleepPlanText.plannedTime(1148)
        let applied = hint(early(true))
        XCTAssertEqual(applied.title, "planhint.early_bedtime_title".l)
        XCTAssertEqual(applied.texts, ["planhint.early_bedtime_awake_body".l])
        XCTAssertEqual(applied.rows, [row("dayplan.row_in_plan", time)])
        let offered = hint(early(false))
        XCTAssertEqual(offered.title, "planhint.early_bedtime_offer_title".l)
        XCTAssertEqual(offered.texts, ["planhint.early_bedtime_offer_body".l])
        XCTAssertEqual(offered.rows, [row("planhint.early_bedtime_offer_row", time)])

        let softApplied = hint(early(true), soft: true)
        XCTAssertEqual(softApplied.title, "planhint.early_bedtime_title_soft".l)
        XCTAssertEqual(softApplied.texts, [])
        XCTAssertEqual(softApplied.rows, applied.rows)
        let softOffered = hint(early(false), soft: true)
        XCTAssertEqual(softOffered.title, "planhint.early_bedtime_title_soft".l)
        XCTAssertEqual(softOffered.texts, ["planhint.early_bedtime_offer_body_soft".l])
        XCTAssertEqual(softOffered.rows, offered.rows)

        let carried = hint(.carryOver(minutes: 20, bedtimeMinutes: 1148))
        XCTAssertEqual(carried.title, "planhint.early_bedtime_title".l)
        XCTAssertEqual(carried.texts, ["planhint.early_bedtime_yesterday_body".l])
        XCTAssertEqual(carried.rows, applied.rows)
        for content in [applied, offered, softApplied, softOffered, carried] {
            XCTAssertNil(content.action)
            XCTAssertEqual(content.control, .hintMenu(.earlyBedtime))
        }
    }

    func testTheOtherHintsWords() {
        typealias Words = (title: String, texts: [String], rows: [SleepNoticeContent.Row])
        let difference = row("dayplan.row_difference", SleepPlanText.plannedLength(65))
        let expected: [(SleepHint, Bool, Words)] = [
            (.shortNight(addedMinutes: 15), false,
             ("planhint.short_night_title", ["planhint.short_night_body"],
              [row("planhint.short_night_row", SleepPlanText.plannedLength(15))])),
            (.shortNight(addedMinutes: 15), true,
             ("planhint.short_night_title_soft", ["planhint.short_night_body_soft"],
              [row("planhint.short_night_row", SleepPlanText.plannedLength(15))])),
            (.shortNap(nextEarlierAndLonger: true), false,
             ("planhint.short_nap_title", ["planhint.short_nap_next_body"], [])),
            (.shortNap(nextEarlierAndLonger: false), false,
             ("planhint.short_nap_title", ["planhint.short_nap_rest_body"], [])),
            (.shortNap(nextEarlierAndLonger: true), true,
             ("planhint.short_nap_title", ["planhint.short_nap_body_soft"], [])),
            (.napAdded, false, ("planhint.nap_added_title", ["planhint.naps_changed_body"], [])),
            (.napRemoved, true, ("planhint.nap_removed_title", ["planhint.naps_changed_body"], [])),
            (.sleepingLonger(overByMinutes: 65, napsLeft: true), false,
             ("planhint.long_sleep_title", ["planhint.long_sleep_body"], [difference])),
            (.sleepingLonger(overByMinutes: 65, napsLeft: false), false,
             ("planhint.long_sleep_title", [], [difference])),
            (.sleepingLonger(overByMinutes: 65, napsLeft: false), true,
             ("planhint.long_sleep_title", ["planhint.long_sleep_body_soft"], [difference])),
            (.bedtimeMoved(bedtimeMinutes: 1208), false,
             ("planhint.bedtime_moved_title", [],
              [exact("dayplan.row_in_schedule", SleepPlanText.clock(1173)),
               row("dayplan.row_in_plan", SleepPlanText.plannedTime(1208))])),
        ]
        for (value, soft, words) in expected {
            let content = hint(value, soft: soft)
            XCTAssertEqual(content.id, value.kind.rawValue)
            XCTAssertEqual(content.title, words.title.l, "\(value)")
            XCTAssertEqual(content.texts, words.texts.map(\.l), "\(value)")
            XCTAssertEqual(content.rows, words.rows, "\(value)")
            XCTAssertNil(content.action, "\(value)")
            XCTAssertEqual(content.control, .hintMenu(value.kind))
        }
    }

    func testTheHintsThatNameANumberInTheirTitle() {
        let awake = hint(.awakeLong(minutes: 163))
        XCTAssertEqual(awake.title,
                       ReportFormat.sentence("planhint.long_awake_title_fmt".l, value: DurationText.minutes(163)))
        XCTAssertEqual(awake.texts, ["planhint.long_awake_body".l])
        XCTAssertEqual(hint(.awakeLong(minutes: 163), soft: true).texts, ["planhint.long_awake_body_soft".l])

        let naps = hint(.napCountMisfit, naps: 5)
        XCTAssertEqual(naps.title, String(format: "planhint.nap_count_title_fmt".l, 5))
        XCTAssertEqual(naps.texts, ["planhint.nap_count_body".l])
        XCTAssertEqual(naps.action, .openSchedule, "the only hint with an action")
    }
}

// MARK: The week's hints

extension HomeSleepContentTests {
    private func trial() -> SleepBasePlan {
        SleepBasePlan.make(row: SleepUsualTable.row(month: 6), wakeMinutes: 427, bedtimeMinutes: 1173, napCount: nil)
    }

    func testFewerNapsOffersTheCountAndKeepsTheOther() {
        let content = hint(.fewerNaps(.init(from: 3, to: 2)))
        XCTAssertNil(content.title)
        XCTAssertEqual(content.texts, ["planhint.fewer_naps_body".l])
        XCTAssertEqual(content.rows, [])
        XCTAssertEqual(content.action, .setNaps(2))
        XCTAssertEqual(content.action?.title, PluralFamily.planHintSetNaps.text(2))
        XCTAssertEqual(content.decline, PluralFamily.planHintKeepNaps.text(3))
        XCTAssertEqual(content.control, .hintMenu(.fewerNaps))
    }

    /// The row is the week's own bedtime, planned and unclamped; the button
    /// names the time offered, which a step holds back.
    func testTheBedtimeShiftShowsTheWeekAndOffersTheStep() {
        let shift = SleepWeekShift.BedtimeShift(direction: .later, gapMinutes: 47.6, bedtimeMinutes: 1410,
                                                scheduleBedtimeMinutes: 1380)
        let content = hint(.weekBedtime(shift))
        XCTAssertNil(content.title)
        XCTAssertEqual(content.texts, ["planhint.week_bedtime_later_body".l])
        XCTAssertEqual(content.rows.map(\.label), ["planhint.week_row".l, "dayplan.row_in_schedule".l])
        XCTAssertEqual(content.rows[0].value, .figure(SleepPlanText.plannedTime(1430)), "≈ 23:50 on the 5-minute grid")
        XCTAssertEqual(content.rows[1].value, .figure(SpokenText(SleepPlanText.clock(1380))))
        XCTAssertEqual(content.action, .moveBedtime(1410))
        XCTAssertEqual(content.action?.title, SleepPlanText.moveBedtime(to: 1410))
        XCTAssertEqual(content.decline, ReportFormat.sentence("planhint.keep_time_fmt".l,
                                                              value: SleepPlanText.clock(1380)))

        let earlier = hint(.weekBedtime(.init(direction: .earlier, gapMinutes: -40, bedtimeMinutes: 1150,
                                              scheduleBedtimeMinutes: 1170)))
        XCTAssertEqual(earlier.texts, ["planhint.week_bedtime_earlier_body".l])
        XCTAssertEqual(earlier.rows[0].value, .figure(SleepPlanText.plannedTime(1130)))
        // A week past midnight reads as the clock does.
        let late = hint(.weekBedtime(.init(direction: .later, gapMinutes: 45, bedtimeMinutes: 1435,
                                           scheduleBedtimeMinutes: 1410)))
        XCTAssertEqual(late.rows[0].value, .figure(SleepPlanText.plannedTime(15)))
    }

    func testTheWakeShiftMovesBothTimes() {
        let content = hint(.weekWake(.shift(direction: .earlier, wakeMinutes: 390, bedtimeMinutes: 1140)))
        XCTAssertEqual(content.texts, ["planhint.week_wake_earlier_body".l])
        XCTAssertEqual(content.rows, [
            .init(label: "schedule.wake".l, value: .figure(SpokenText(SleepPlanText.clock(390)))),
            .init(label: "schedule.bedtime".l, value: .figure(SpokenText(SleepPlanText.clock(1140)))),
        ])
        XCTAssertEqual(content.action, .moveBoth(wake: 390, bedtime: 1140))
        XCTAssertEqual(content.action?.title, "planhint.move_both".l)
        XCTAssertEqual(content.decline, "planhint.keep_both".l)
        let later = hint(.weekWake(.shift(direction: .later, wakeMinutes: 470, bedtimeMinutes: 1220)))
        XCTAssertEqual(later.texts, ["planhint.week_wake_later_body".l])
    }

    func testAVariedWakeIsANoteWithNoButton() {
        let content = hint(.weekWake(.spread(minutes: 75)))
        XCTAssertEqual(content.texts, ["planhint.wake_varied_body".l])
        XCTAssertEqual(content.rows, [])
        XCTAssertNil(content.action)
        XCTAssertNil(content.decline)
        XCTAssertEqual(content.control, .hintMenu(.weekWake))
    }

    func testTheAdviceSaysWhichNightAndOffersItsBedtime() {
        let short = hint(.bedtimeAdvice(.init(direction: .earlier, bedtimeMinutes: 1140, trial: trial())))
        XCTAssertEqual(short.texts, ["planhint.advice_short_night_body".l])
        XCTAssertEqual(short.rows, [
            .init(label: "planhint.suggested_bedtime_row".l, value: .figure(SpokenText(SleepPlanText.clock(1140)))),
            .init(label: "dayplan.row_in_schedule".l, value: .figure(SpokenText(SleepPlanText.clock(1173)))),
        ])
        XCTAssertEqual(short.action, .moveBedtime(1140))
        XCTAssertEqual(short.decline, ReportFormat.sentence("planhint.keep_time_fmt".l,
                                                            value: SleepPlanText.clock(1173)))
        let long = hint(.bedtimeAdvice(.init(direction: .later, bedtimeMinutes: 1200, trial: trial())))
        XCTAssertEqual(long.texts, ["planhint.advice_long_night_body".l])
    }

    /// The eight of the day have no "no": their menu is the way to dismiss.
    func testOnlyTheWeeksHintsHaveANo() {
        for hint: SleepHint in [.shortNap(nextEarlierAndLonger: true), .napCountMisfit, .bedtimeMoved(bedtimeMinutes: 1180),
                                .awakeLong(minutes: 150)] {
            XCTAssertNil(self.hint(hint).decline, "\(hint)")
        }
    }
}
