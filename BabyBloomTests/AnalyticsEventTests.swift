import XCTest
@testable import BabyBloom

/// The payload guard: every event the app can send maps to an allow-listed
/// name, allow-listed keys, and values of an allow-listed type — tokens from a
/// closed vocabulary, Bools, and two Ints (`seconds_visible`, the onboarding
/// `flow_version`). `.int` itself
/// takes any Int; what keeps other numbers out is this list, together with the
/// closed enum and the exhaustiveness guard below.
///
/// The allow-list below is a SECOND, independent statement of the contract. It
/// is meant to be edited by hand when an event is added, so a new property is
/// a decision someone made on purpose rather than a side effect.
final class AnalyticsEventTests: XCTestCase {

    private enum Expected: Equatable {
        case bool
        case int
        case token(Set<String>)
    }

    /// The pages the current flow walks, in no particular order.
    private static let stepPages: Set<String> = [
        "welcome", "name", "birth", "schedule", "feeding", "growth", "fact",
        "growth_showcase", "notifications", "widgets",
    ]
    /// Every id the token may carry: the current pages plus the two retired
    /// with the flow that ended on the paywall.
    private static let pages: Set<String> = stepPages.union(["generating", "premium"])
    private static let plans: Set<String> = ["weekly", "monthly", "yearly"]
    private static let kinds: Set<String> = ["feeding", "sleep", "diaper", "growth", "event"]
    /// One total across kinds, with edges clear of the clinical 8-12 feeds a day.
    private static let totals: Set<String> = ["0", "1-5", "6-15", "16+"]
    private static let contents: Set<String> = [
        "first_result_days", "first_result_point", "first_week", "history_edge", "month_report", "growth_point",
    ]

    private static let allowList: [String: [String: Expected]] = [
        "onboarding_page_viewed":  ["page": .token(pages), "flow_version": .int],
        "onboarding_completed":    ["birth_measurements_known": .bool, "flow_version": .int],
        "paywall_shown":           ["source": .token(["onboarding", "settings", "history_lock", "locked_card", "events", "doctor_report", "offer",
                                                      "weekly_chart"]),
                                    "content": .token(contents),
                                    "tracker": .token(["feeding", "sleep", "diaper"])],
        "plan_selected":           ["plan": .token(plans)],
        "purchase_result":         ["plan": .token(plans),
                                    "result": .token(["success", "cancelled", "failed", "pending",
                                                      "already_subscribed"])],
        "restore_result":          ["result": .token(["found", "not_found", "failed", "cancelled"])],
        "paywall_closed_x":        ["seconds_visible": .int],
        "first_entry":             ["kind": .token(kinds)],
        // One aggregate a day — never an event per entry, never a per-kind
        // count: presence per kind and one bucketed total (DECISIONS 2026-09-23).
        "daily_activity":          ["feeding": .bool, "sleep": .bool, "diaper": .bool,
                                    "growth": .bool, "event": .bool, "total": .token(totals)],
        "notification_permission": ["granted": .bool],
        "widget_installed":        [:],
        "history_lock_shown":      ["surface": .token(["feeding", "sleep", "diaper", "events", "recent_activity"])],
        "review_prompt_requested": [:],
        // Names only: how often the Lock Screen timer is used, nothing
        // about the timer itself.
        "live_activity_started":                  [:],
        "live_activity_stopped_from_lock_screen": [:],
        // That the widget's button started a feed, nothing about the feed.
        "widget_feeding_logged":                  [:],
        // That the weekly card was seen, none of its figures.
        "weekly_summary_viewed":                  [:],
        // Which offer card, and whether it timed out; none of its figures.
        "offer_shown":             ["content": .token(contents)],
        "offer_closed":            ["content": .token(contents), "expired": .bool],
        "offer_tapped":            ["content": .token(contents)],
        // The day plan's uses: which state, choice or screen, never a time, a
        // figure or a name; sent the next day at noon of the day (below).
        "sleep_card_state_seen":   ["state": .token(["topping_up", "sleep_running", "empty", "night_waking",
                                                     "early_morning", "night_not_logged", "day_not_started",
                                                     "night_only", "seems_not_logged", "getting_acquainted",
                                                     "time_to_sleep", "just_woke", "soon", "next_sleep"])],
        "home_sleep_logged":       ["action": .token(["fell_asleep", "woke_up"])],
        "sleep_question_answered": ["topic": .token(["start", "type", "wake", "early", "midnight"]),
                                    "answer": .token(["time_kept", "time_changed", "nap", "night"])],
        "sleep_hint_dismissed":    ["hint": .token(["early_bedtime", "awake_long", "nap_count_misfit", "short_night",
                                                    "short_nap", "nap_count_changed", "sleeping_longer",
                                                    "bedtime_moved", "fewer_naps", "week_bedtime", "week_wake",
                                                    "bedtime_advice"]),
                                    "how": .token(["today", "for_good"])],
        "sleep_schedule_changed":  ["field": .token(["wake", "bedtime", "naps"]),
                                    "source": .token(["schedule", "home", "onboarding"])],
        "sleep_reminder_switched": ["reminder": .token(["before_nap", "before_bedtime", "before_wake", "own"]),
                                    "on": .bool],
        "day_plan_opened":         ["from": .token(["home", "sleep"])],
        "next_feeding_shown":      ["line": .token(["next", "last"])],
        // 1.6: which step, part, period or choice, never a time or a figure;
        // sent the next day at noon of the day, as the day plan's uses.
        "plan_strip_seen":         ["step": .token(["zero", "one", "two", "three"])],
        "plan_fit_switched":       ["on": .bool],
        "sleep_hint_shown":        ["hint": .token(weekHints)],
        "sleep_hint_tapped":       ["hint": .token(weekHints), "button": .token(["action", "no"])],
        "plan_tomorrow_seen":      [:],
        "energy_seen":             ["state": .token(["zones", "sleeping", "past"])],
        "rhythm_part_opened":      ["part": .token(["days", "trends", "day_rhythm"])],
        "sleep_trends_seen":       ["period": .token(["week", "month", "six_months", "year"])],
        "my_schedule_saved":       ["action": .token(["fixed", "cleared"])],
        "time_entry_chosen":       ["choice": .token(["wheels", "keypad"])],
        "age_format_chosen":       ["choice": .token(["automatic", "months_days", "months_decimal"])],
        "widget_sleep_logged":     ["action": .token(["fell_asleep", "woke_up"])],
        // Which Premium part's locked card; sent at once, as the paywall is.
        "locked_card_tapped":      ["entry": .token(["plan", "trends", "day_rhythm"])],
    ]

    /// The four hints read from the week's history.
    private static let weekHints: Set<String> = ["fewer_naps", "week_bedtime", "week_wake", "bedtime_advice"]

    /// The events that travel the day after, at noon of their day.
    private static let nextDayNames: Set<String> = [
        "daily_activity", "sleep_card_state_seen", "home_sleep_logged", "sleep_question_answered",
        "sleep_hint_dismissed", "sleep_schedule_changed", "sleep_reminder_switched", "day_plan_opened",
        "next_feeding_shown", "plan_strip_seen", "plan_fit_switched", "sleep_hint_shown", "sleep_hint_tapped",
        "plan_tomorrow_seen", "energy_seen", "rhythm_part_opened", "sleep_trends_seen", "my_schedule_saved",
        "time_entry_chosen", "age_format_chosen", "widget_sleep_logged",
    ]

    /// Keys an event carries only in some of its forms.
    private static let optionalKeys: [String: Set<String>] = [
        "paywall_shown": ["content", "tracker"],
    ]

    /// Every event carries this, added by the facade rather than by a case.
    private static let buildChannel: (key: String, values: Set<String>) =
        ("build_channel", ["appstore", "testflight", "development", "simulator"])

    /// Every case, with every value of every token parameter.
    private static var everyEvent: [AnalyticsEvent] {
        var events: [AnalyticsEvent] = []
        events += AnalyticsEvent.OnboardingPage.allCases.map { .onboardingPageViewed($0) }
        events += [true, false].map { .onboardingCompleted(birthMeasurementsKnown: $0) }
        events += AnalyticsEvent.PaywallSource.allCases.map { .paywallShown($0) }
        events += OfferContent.allCases.map { .paywallShown(.offer, offer: $0) }
        events += AnalyticsEvent.ChartTracker.allCases.map { .paywallShown(.weeklyChart, tracker: $0) }
        events += AnalyticsEvent.Plan.allCases.map { .planSelected($0) }
        for plan in AnalyticsEvent.Plan.allCases {
            events += AnalyticsEvent.PurchaseOutcome.allCases.map { .purchaseResult(plan, $0) }
        }
        events += AnalyticsEvent.RestoreOutcome.allCases.map { .restoreResult($0) }
        events += [0, 7, 3_600].map { .paywallClosedX(secondsVisible: $0) }
        events += AnalyticsEvent.EntryKind.allCases.map { .firstEntry($0) }
        // Every total bucket, with kinds both present and absent.
        events += [0, 1, 3, 8].map {
            .dailyActivity(AnalyticsEvent.DailyActivity(
                AnalyticsEvent.DayCounts(feeding: $0, sleep: 0, diaper: $0, growth: 0, event: $0),
                reportedAt: Date(timeIntervalSince1970: 1_790_000_000)))
        }
        events += [true, false].map { .notificationPermission(granted: $0) }
        events.append(.widgetInstalled)
        events += AnalyticsEvent.HistorySurface.allCases.map { .historyLockShown($0) }
        events.append(.reviewPromptRequested)
        events += [.liveActivityStarted, .liveActivityStoppedFromLockScreen, .widgetFeedingLogged,
                   .weeklySummaryViewed]
        events += OfferContent.allCases.map { .offerShown($0) }
        events += OfferContent.allCases.flatMap { content in [true, false].map { .offerClosed(content, expired: $0) } }
        events += OfferContent.allCases.map { .offerTapped($0) }
        events += everyDayPlanUse.map { .dayPlanUsed($0, reportedAt: Date(timeIntervalSince1970: 1_790_000_000)) }
        events += AnalyticsEvent.LockedEntry.allCases.map { .lockedCardTapped($0) }
        return events
    }

    /// Every use with every value of its tokens.
    private static var everyDayPlanUse: [AnalyticsEvent.DayPlanUse] {
        typealias E = AnalyticsEvent
        var uses: [E.DayPlanUse] = []
        uses += E.CardState.allCases.map { .cardSeen($0) }
        uses += E.HomeLog.allCases.map { .homeSleepLogged($0) }
        uses += E.QuestionTopic.allCases.flatMap { topic in E.QuestionAnswer.allCases.map { .questionAnswered(topic, $0) } }
        uses += E.HintKind.allCases.flatMap { hint in E.HintDismissal.allCases.map { .hintDismissed(hint, $0) } }
        uses += E.ScheduleField.allCases.flatMap { field in E.ScheduleSource.allCases.map { .scheduleChanged(field, $0) } }
        uses += E.ReminderKind.allCases.flatMap { kind in [true, false].map { .reminderSwitched(kind, isOn: $0) } }
        uses += E.PlanEntry.allCases.map { .planOpened($0) }
        uses += E.FeedingLineKind.allCases.map { .feedingLineShown($0) }
        uses += E.StripStep.allCases.map { .stripSeen($0) }
        uses += [true, false].map { .fitSwitched(isOn: $0) }
        uses += E.WeekHint.allCases.map { .weekHintShown($0) }
        uses += E.WeekHint.allCases.flatMap { hint in E.WeekHintButton.allCases.map { .weekHintTapped(hint, $0) } }
        uses.append(.tomorrowSeen)
        uses += E.EnergyState.allCases.map { .energySeen($0) }
        uses += E.RhythmPart.allCases.map { .rhythmPartOpened($0) }
        uses += E.TrendsPeriod.allCases.map { .trendsSeen($0) }
        uses += E.NapTimesChange.allCases.map { .napTimesSaved($0) }
        uses += E.TimeEntryChoice.allCases.map { .timeEntryChosen($0) }
        uses += E.AgeFormatChoice.allCases.map { .ageFormatChosen($0) }
        uses += E.HomeLog.allCases.map { .widgetSleepLogged($0) }
        return uses
    }

    /// Does not run: a new use does not compile until it is walked above.
    private func dayPlanExhaustivenessGuard(_ use: AnalyticsEvent.DayPlanUse) {
        switch use {
        case .cardSeen, .homeSleepLogged, .questionAnswered, .hintDismissed, .scheduleChanged, .reminderSwitched,
             .planOpened, .feedingLineShown, .stripSeen, .fitSwitched, .weekHintShown, .weekHintTapped,
             .tomorrowSeen, .energySeen, .rhythmPartOpened, .trendsSeen, .napTimesSaved, .timeEntryChosen,
             .ageFormatChosen, .widgetSleepLogged:
            break
        }
    }

    /// Does not run; it exists to stop COMPILING when a case is added, so the
    /// author is sent here to extend `everyEvent` and the allow-list.
    private func exhaustivenessGuard(_ event: AnalyticsEvent) {
        switch event {
        case .onboardingPageViewed, .onboardingCompleted, .paywallShown, .planSelected,
             .purchaseResult, .restoreResult, .paywallClosedX, .firstEntry, .dailyActivity,
             .notificationPermission, .widgetInstalled, .historyLockShown, .reviewPromptRequested,
             .liveActivityStarted, .liveActivityStoppedFromLockScreen, .widgetFeedingLogged,
             .weeklySummaryViewed, .offerShown, .offerClosed, .offerTapped, .dayPlanUsed, .lockedCardTapped:
            break
        }
    }

    func testTheWalkCoversEveryEventName() {
        XCTAssertEqual(Set(Self.everyEvent.map(\.name)), Set(AnalyticsEvent.Name.allCases))
        XCTAssertEqual(Set(AnalyticsEvent.Name.allCases.map(\.rawValue)), Set(Self.allowList.keys))
    }

    func testEveryEventMapsToAnAllowListedPayload() {
        for channel in AnalyticsEvent.BuildChannel.allCases {
            for event in Self.everyEvent {
                let payload = event.payload(channel: channel)
                guard let expected = Self.allowList[payload.name] else {
                    XCTFail("\(payload.name) is not allow-listed"); continue
                }
                let keys = Set(payload.properties.keys)
                let required = Set(expected.keys).subtracting(Self.optionalKeys[payload.name] ?? [])
                XCTAssertTrue(keys.isSubset(of: Set(expected.keys).union([Self.buildChannel.key])),
                              "keys of \(payload.name)")
                XCTAssertTrue(required.union([Self.buildChannel.key]).isSubset(of: keys),
                              "required keys of \(payload.name)")
                for (key, value) in payload.properties {
                    if key == Self.buildChannel.key {
                        guard case .token(let token) = value.storage else {
                            XCTFail("build_channel is not a token"); continue
                        }
                        XCTAssertTrue(Self.buildChannel.values.contains(token))
                        continue
                    }
                    switch (expected[key], value.storage) {
                    case (.bool?, .bool), (.int?, .int):
                        break
                    case (.token(let allowed)?, .token(let token)):
                        XCTAssertTrue(allowed.contains(token), "\(payload.name).\(key) = \(token)")
                    default:
                        XCTFail("\(payload.name).\(key) has an unexpected type: \(value.storage)")
                    }
                }
            }
        }
    }

    func testNamesAndKeysAreStableSnakeCase() {
        let snake = /^[a-z][a-z0-9_]{0,39}$/
        for name in AnalyticsEvent.Name.allCases {
            XCTAssertNotNil(name.rawValue.wholeMatch(of: snake), name.rawValue)
        }
        for key in AnalyticsEvent.Key.allCases {
            XCTAssertNotNil(key.rawValue.wholeMatch(of: snake), key.rawValue)
        }
    }

    func testEveryOnboardingStepHasItsOwnPageID() {
        let ids = OnboardingStep.allCases.map { AnalyticsEvent.OnboardingPage($0).rawValue }
        XCTAssertEqual(ids.count, Set(ids).count, "two steps share a page id")
        XCTAssertEqual(Set(ids), Self.stepPages)
    }

    /// The retired ids stay reserved: no step of the current flow sends them.
    func testNoStepSendsARetiredPageID() {
        let ids = Set(OnboardingStep.allCases.map { AnalyticsEvent.OnboardingPage($0) })
        XCTAssertFalse(ids.contains(.generating))
        XCTAssertFalse(ids.contains(.premium))
    }

    /// Both onboarding events carry the flow version, so the funnel of this
    /// flow is never mixed with the ones before it: the ten pages send 3.
    func testOnboardingEventsCarryTheFlowVersion() {
        let events: [AnalyticsEvent] = [
            .onboardingPageViewed(.welcome), .onboardingPageViewed(.widgets),
            .onboardingCompleted(birthMeasurementsKnown: true),
        ]
        for event in events {
            XCTAssertEqual(event.properties[.flowVersion], .int(3), "\(event)")
        }
    }

    /// The schedule page made the flow one page longer, so it is a flow of
    /// its own; the pages it shares with version 2 keep their ids, as the
    /// ids are not positions.
    func testTheFlowIsVersionThreeAndShiftsNoPage() {
        XCTAssertEqual(AnalyticsEvent.OnboardingPage.flowVersion, 3)
        XCTAssertEqual(AnalyticsEvent.OnboardingPage(.schedule).rawValue, "schedule")
        let ids = OnboardingStep.flow().map { AnalyticsEvent.OnboardingPage($0).rawValue }
        XCTAssertEqual(ids.filter { $0 != "schedule" }, [
            "welcome", "name", "birth", "feeding", "growth",
            "fact", "growth_showcase", "notifications", "widgets",
        ])
    }

    /// The day plan's uses travel like `daily_activity`: at noon of the day
    /// they speak for, outside any session, with no number at all. Every
    /// other event keeps the SDK's own time.
    func testOnlyTheDaysReportsTravelAtNoonOutsideASession() {
        for event in Self.everyEvent {
            let payload = event.payload(channel: .appstore)
            if Self.nextDayNames.contains(payload.name) {
                XCTAssertNotNil(payload.timestamp, payload.name)
                XCTAssertTrue(payload.outsideSession, payload.name)
            } else {
                XCTAssertNil(payload.timestamp, payload.name)
                XCTAssertFalse(payload.outsideSession, payload.name)
            }
            if Self.nextDayNames.contains(payload.name), payload.name != "daily_activity" {
                for (key, value) in payload.properties {
                    if case .int = value.storage { XCTFail("\(payload.name).\(key) is a number") }
                }
            }
        }
    }

    /// A schedule save is reported per field it changed, never by its value;
    /// a field cleared back to the age's default is a change too.
    @MainActor
    func testAScheduleSaveNamesEachFieldItChanged() {
        typealias Saved = SleepScheduleEdit.Saved
        let stored = Saved(wakeMinutes: 420, bedtimeMinutes: nil, napCount: 2)
        XCTAssertEqual(SleepScheduleStore.changedFields(stored, from: stored), [])
        XCTAssertEqual(SleepScheduleStore.changedFields(Saved(wakeMinutes: nil, bedtimeMinutes: 1170, napCount: 3),
                                                        from: stored), [.wake, .bedtime, .naps])
        XCTAssertEqual(SleepScheduleStore.changedFields(Saved(wakeMinutes: 420, bedtimeMinutes: nil, napCount: 1),
                                                        from: stored), [.naps])
    }

    /// My schedule reports that a nap time was fixed or cleared, never which
    /// or how many; a save that leaves the fixed times as they were (a nap
    /// count edit included) says nothing.
    @MainActor
    func testMyScheduleNamesAFixOrAClearOfTheNapTimes() {
        typealias Saved = SleepScheduleEdit.Saved
        let none = Saved(wakeMinutes: 420, bedtimeMinutes: nil, napCount: 2)
        var one = none
        one.fixedNapTimes = [540, -1]
        var moved = none
        moved.fixedNapTimes = [555, -1]
        var two = none
        two.fixedNapTimes = [540, 780]
        XCTAssertNil(SleepScheduleStore.napTimesChange(one, from: one))
        XCTAssertEqual(SleepScheduleStore.napTimesChange(one, from: none), .fixed)
        XCTAssertEqual(SleepScheduleStore.napTimesChange(moved, from: one), .fixed)
        XCTAssertEqual(SleepScheduleStore.napTimesChange(two, from: one), .fixed)
        XCTAssertEqual(SleepScheduleStore.napTimesChange(one, from: two), .cleared)
        XCTAssertEqual(SleepScheduleStore.napTimesChange(none, from: two), .cleared)
        // A nap count edit pads or drops slots: only the values count.
        var padded = none
        padded.fixedNapTimes = [540, -1, -1, -1]
        XCTAssertNil(SleepScheduleStore.napTimesChange(padded, from: one))
        XCTAssertNil(SleepScheduleStore.napTimesChange(one, from: padded))
        var auto = one
        auto.napCount = nil
        auto.fixedNapTimes = nil
        XCTAssertEqual(SleepScheduleStore.napTimesChange(auto, from: one), .cleared)
        XCTAssertNil(SleepScheduleStore.napTimesChange(none, from: none))
    }

    /// Shown and tapped are reported for the four hints of the week only;
    /// the strip names a step of its three, nothing past them.
    func testOnlyTheWeeksHintsAndTheStripsThreeStepsHaveIDs() {
        let week = SleepHint.Kind.allCases.compactMap(AnalyticsEvent.WeekHint.init)
        XCTAssertEqual(week.map(\.rawValue), SleepHint.Kind.ofTheWeek.map { AnalyticsEvent.HintKind($0).rawValue })
        XCTAssertEqual((0 ... BBPlanStrip.segments).compactMap(AnalyticsEvent.StripStep.init(filled:)),
                       AnalyticsEvent.StripStep.allCases)
        XCTAssertNil(AnalyticsEvent.StripStep(filled: BBPlanStrip.segments + 1))
        XCTAssertNil(AnalyticsEvent.StripStep(filled: -1))
    }

    /// The parts, periods and the two settings each have their own id.
    func testTheRhythmTokensAreOneToOne() {
        XCTAssertEqual(Set(RhythmView.Part.allCases.map { AnalyticsEvent.RhythmPart($0) }).count,
                       RhythmView.Part.allCases.count)
        XCTAssertEqual(Set(SleepTrends.Period.allCases.map { AnalyticsEvent.TrendsPeriod($0) }).count,
                       SleepTrends.Period.allCases.count)
        XCTAssertEqual(Set(TimeEntry.allCases.map { AnalyticsEvent.TimeEntryChoice($0) }).count, TimeEntry.allCases.count)
        XCTAssertEqual(Set(AgeFormat.allCases.map { AnalyticsEvent.AgeFormatChoice($0) }).count, AgeFormat.allCases.count)
    }

    /// Each card state, hint, question and reminder kind has its own id, and
    /// every id is snake case like the names.
    func testTheDayPlansTokensAreOneToOneAndSnakeCase() {
        let snake = /^[a-z][a-z0-9_]{0,39}$/
        let states = SleepCard.State.allCases.map { AnalyticsEvent.CardState($0).rawValue }
        XCTAssertEqual(Set(states).count, SleepCard.State.allCases.count)
        let hints = SleepHint.Kind.allCases.map { AnalyticsEvent.HintKind($0).rawValue }
        XCTAssertEqual(Set(hints).count, SleepHint.Kind.allCases.count)
        let reminders = SleepPlanDeviceSettings.ReminderKind.allCases.map { AnalyticsEvent.ReminderKind($0) }
        XCTAssertEqual(Set(reminders).count, reminders.count)
        XCTAssertFalse(reminders.contains(.own))
        for use in Self.everyDayPlanUse {
            for case .token(let token) in use.properties.values.map(\.storage) {
                XCTAssertNotNil(token.wholeMatch(of: snake), token)
            }
        }
    }

    @MainActor func testPlanComesOnlyFromTheThreeProductIDs() {
        XCTAssertEqual(AnalyticsEvent.Plan(productID: SubscriptionManager.weeklyID), .weekly)
        XCTAssertEqual(AnalyticsEvent.Plan(productID: SubscriptionManager.monthlyID), .monthly)
        XCTAssertEqual(AnalyticsEvent.Plan(productID: SubscriptionManager.yearlyID), .yearly)
        XCTAssertNil(AnalyticsEvent.Plan(productID: "com.nenita.app.premium.lifetime"))
    }

    func testTheTotalIsBucketedAtTheAgreedEdges() {
        let expected: [(Int, String)] = [(0, "0"), (1, "1-5"), (5, "1-5"), (6, "6-15"),
                                         (15, "6-15"), (16, "16+"), (80, "16+"), (-1, "0")]
        for (count, bucket) in expected {
            XCTAssertEqual(AnalyticsEvent.TotalBucket(count: count).rawValue, bucket, "count \(count)")
        }
    }

    /// A day says which kinds were logged and roughly how much in all — never
    /// how many feeds — and travels at noon of that day, outside any session.
    func testDailyActivityCarriesPresenceATotalAndItsOwnNoon() {
        let noon = Date(timeIntervalSince1970: 1_790_000_000)
        let counts = AnalyticsEvent.DayCounts(feeding: 9, sleep: 3, diaper: 0, growth: 1, event: 0)
        let payload = AnalyticsEvent.dailyActivity(AnalyticsEvent.DailyActivity(counts, reportedAt: noon))
            .payload(channel: .appstore)
        XCTAssertEqual(payload.properties["feeding"], .bool(true))
        XCTAssertEqual(payload.properties["sleep"], .bool(true))
        XCTAssertEqual(payload.properties["diaper"], .bool(false))
        XCTAssertEqual(payload.properties["growth"], .bool(true))
        XCTAssertEqual(payload.properties["event"], .bool(false))
        XCTAssertEqual(payload.properties["total"], .token(AnalyticsEvent.TotalBucket.sixToFifteen))
        XCTAssertEqual(payload.timestamp, noon)
        XCTAssertTrue(payload.outsideSession)
        // Every other event keeps the SDK's own time and session.
        let other = AnalyticsEvent.reviewPromptRequested.payload(channel: .appstore)
        XCTAssertNil(other.timestamp)
        XCTAssertFalse(other.outsideSession)
    }

    /// The same order AmplitudeCore's own detection uses, so dev and tester
    /// traffic never reads as `appstore`.
    func testBuildChannelKeepsEverythingButTheStoreOutOfAppstore() {
        typealias C = AnalyticsEvent.BuildChannel
        XCTAssertEqual(C.detect(isSimulator: true, hasEmbeddedProfile: false, receiptName: "receipt"), .simulator)
        XCTAssertEqual(C.detect(isSimulator: false, hasEmbeddedProfile: true, receiptName: "sandboxReceipt"), .development)
        XCTAssertEqual(C.detect(isSimulator: false, hasEmbeddedProfile: true, receiptName: nil), .development)
        XCTAssertEqual(C.detect(isSimulator: false, hasEmbeddedProfile: false, receiptName: "sandboxReceipt"), .testflight)
        XCTAssertEqual(C.detect(isSimulator: false, hasEmbeddedProfile: false, receiptName: "receipt"), .appstore)
    }

    func testSecondsVisibleIsWholeAndNeverNegative() {
        let shown = Date(timeIntervalSinceReferenceDate: 1_000)
        XCTAssertEqual(AnalyticsEvent.paywallClosedX(since: shown, now: shown.addingTimeInterval(12.9)),
                       .paywallClosedX(secondsVisible: 12))
        // A clock moved backwards must not send a negative duration.
        XCTAssertEqual(AnalyticsEvent.paywallClosedX(since: shown, now: shown.addingTimeInterval(-60)),
                       .paywallClosedX(secondsVisible: 0))
    }
}
