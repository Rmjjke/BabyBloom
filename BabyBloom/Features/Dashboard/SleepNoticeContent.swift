import Foundation

/// The notice under the card as it is shown: its words, its values and what
/// can be tapped. The view only lays it out. Every sentence comes whole from
/// the localization; none is joined here.
struct SleepNoticeContent: Equatable {
    struct Row: Equatable {
        enum Value: Equatable {
            case figure(SpokenText)
            /// Two sentences; a line may break between them.
            case change(before: String, now: String, spoken: String)
        }

        let label: String
        let value: Value
    }

    enum Action: Equatable {
        /// The time the button names, stored as it is: worked out again at
        /// the tap, it could be another one.
        case moveBedtime(Int)
        case setNaps(Int)
        /// Wake and bedtime together, so the day keeps its length.
        case moveBoth(wake: Int, bedtime: Int)
        case openSchedule
        case addSleep

        var title: String {
            switch self {
            case .moveBedtime(let minutes): return SleepPlanText.moveBedtime(to: minutes)
            case .setNaps(let count): return PluralFamily.planHintSetNaps.text(count)
            case .moveBoth: return "planhint.move_both".l
            case .openSchedule: return "schedule.open".l
            case .addSleep: return "sheet.add_sleep".l
            }
        }
    }

    enum Control: Equatable {
        /// `label` names the notice it closes: focus can land on it first.
        case close(label: String)
        case hintMenu(SleepHint.Kind)
    }

    /// The age a new-age notice names: the one its plan was made for, not
    /// the age crossed, which can be months ago.
    struct Age: Equatable {
        let month: Int
        let isCorrected: Bool
    }

    let id: String
    var title: String?
    var texts: [String] = []
    var rows: [Row] = []
    var action: Action?
    /// A week hint's "no", beside its action: it keeps what the schedule says.
    var decline: String?
    var control: Control?

    init(notice: SleepNotice, plan: SleepDayPlan, schedule: SleepSchedule, age: Age, weakEvidence: Bool) {
        id = notice.id
        switch notice {
        case .scheduleMisfit(let misfit):
            title = "schedule.fit_title".l
            texts = [misfit.reason]
            rows = misfit.rows.map { Row(label: $0.label, value: .figure(SpokenText($0.value))) }
            action = misfit.fixBedtimeMinutes.map(Action.moveBedtime) ?? .openSchedule
        case .checkSchedule:
            title = "notice.schedule_title".l
            texts = ["notice.schedule_body".l]
            rows = [Self.exact("schedule.wake", SleepPlanText.clock(schedule.wakeMinutes)),
                    Self.exact("schedule.bedtime", SleepPlanText.clock(schedule.bedtimeMinutes))]
            action = .openSchedule
            control = .close(label: "notice.a11y_schedule_close".l)
        case .newAge(let step):
            setNewAge(step, age: age)
        case .lapse:
            title = "notice.lapse_title".l
            texts = ["notice.lapse_body".l]
            control = .close(label: "notice.lapse_a11y_close".l)
        case .addSleeps:
            title = "notice.missing_title".l
            texts = ["notice.missing_body".l]
            action = .addSleep
            control = .close(label: "notice.a11y_missing_close".l)
        case .hint(let hint):
            control = .hintMenu(hint.kind)
            setHint(hint, plan: plan, schedule: schedule, soft: weakEvidence)
        }
    }

    // MARK: New age

    private mutating func setNewAge(_ step: SleepNewAge, age: Age) {
        // At 3 months the plan is still practice, not consensus.
        let soft = step.month == 3 && step.changed
        title = (!step.changed ? "newage.same_title" : soft ? "newage.changed_title_soft" : "newage.changed_title").l
        texts = [String(format: (age.isCorrected ? "growth.corrected_age_fmt" : "newage.age_fmt").l,
                        PluralFamily.ageMonths.text(age.month))]
        if soft { texts.append("newage.changed_body_soft".l) }

        let (before, now) = (step.before, step.now)
        if before.napCount != now.napCount {
            rows.append(Self.change("schedule.naps", from: Self.naps(before.napCount), to: Self.naps(now.napCount)))
        }
        if before.daySleepMinutes != now.daySleepMinutes {
            rows.append(Self.change("newage.row_day_sleep", from: SleepPlanText.plannedLength(before.daySleepMinutes),
                                    to: SleepPlanText.plannedLength(now.daySleepMinutes)))
        }
        if before.longestWindowMinutes != now.longestWindowMinutes {
            rows.append(Self.change("newage.row_longest_awake",
                                    from: SleepPlanText.plannedLength(before.longestWindowMinutes),
                                    to: SleepPlanText.plannedLength(now.longestWindowMinutes)))
        }
        action = step.moveBedtimeTo.map(Action.moveBedtime)
        control = .close(label: "newage.a11y_close".l)
    }

    private static func naps(_ count: Int) -> SpokenText {
        SpokenText(count == 0 ? "schedule.naps_none".l : "\(count)")
    }

    // MARK: Hints

    private mutating func setHint(_ hint: SleepHint, plan: SleepDayPlan, schedule: SleepSchedule, soft: Bool) {
        func say(_ title: String?, _ text: String?) {
            self.title = title.map(\.l)
            texts = text.map { [$0.l] } ?? []
        }
        switch hint {
        case .earlyBedtime(let early) where early.applied:
            say(soft ? "planhint.early_bedtime_title_soft" : "planhint.early_bedtime_title",
                soft ? nil : "planhint.early_bedtime_awake_body")
            rows = [Self.planned("dayplan.row_in_plan", at: early.bedtimeMinutes)]
        case .earlyBedtime(let early):
            say(soft ? "planhint.early_bedtime_title_soft" : "planhint.early_bedtime_offer_title",
                soft ? "planhint.early_bedtime_offer_body_soft" : "planhint.early_bedtime_offer_body")
            // Not "In the plan": the plan has not moved.
            rows = [Self.planned("planhint.early_bedtime_offer_row", at: early.bedtimeMinutes)]
        case .carryOver(_, let bedtime):
            say("planhint.early_bedtime_title", "planhint.early_bedtime_yesterday_body")
            rows = [Self.planned("dayplan.row_in_plan", at: bedtime)]
        case .awakeLong(let minutes):
            title = ReportFormat.sentence("planhint.long_awake_title_fmt".l, value: DurationText.minutes(minutes))
            texts = [(soft ? "planhint.long_awake_body_soft" : "planhint.long_awake_body").l]
        case .napCountMisfit:
            title = String(format: "planhint.nap_count_title_fmt".l, schedule.napCount ?? plan.base.napCount)
            texts = ["planhint.nap_count_body".l]
            action = .openSchedule
        case .shortNight(let added):
            say(soft ? "planhint.short_night_title_soft" : "planhint.short_night_title",
                soft ? "planhint.short_night_body_soft" : "planhint.short_night_body")
            rows = [Self.planned("planhint.short_night_row", length: added)]
        case .shortNap(let nextEarlierAndLonger):
            say("planhint.short_nap_title",
                soft ? "planhint.short_nap_body_soft"
                    : nextEarlierAndLonger ? "planhint.short_nap_next_body" : "planhint.short_nap_rest_body")
        case .napAdded:
            say("planhint.nap_added_title", "planhint.naps_changed_body")
        case .napRemoved:
            say("planhint.nap_removed_title", "planhint.naps_changed_body")
        case .sleepingLonger(let overBy, let napsLeft):
            say("planhint.long_sleep_title",
                soft ? "planhint.long_sleep_body_soft" : napsLeft ? "planhint.long_sleep_body" : nil)
            rows = [Self.planned("dayplan.row_difference", length: overBy)]
        case .bedtimeMoved(let bedtime):
            say("planhint.bedtime_moved_title", nil)
            rows = [Self.exact("dayplan.row_in_schedule", SleepPlanText.clock(plan.scheduleBedtimeMinutes)),
                    Self.planned("dayplan.row_in_plan", at: bedtime)]
        case .fewerNaps(let offer):
            say(nil, "planhint.fewer_naps_body")
            action = .setNaps(offer.to)
            decline = PluralFamily.planHintKeepNaps.text(offer.from)
        case .weekBedtime(let shift):
            say(nil, shift.direction == .later ? "planhint.week_bedtime_later_body"
                                               : "planhint.week_bedtime_earlier_body")
            // The week's own bedtime, as the days were; the button names the
            // time offered, which a step may hold back.
            let week = Int((Double(shift.scheduleBedtimeMinutes) + shift.gapMinutes).rounded())
            rows = [Self.planned("planhint.week_row", at: week),
                    Self.exact("dayplan.row_in_schedule", SleepPlanText.clock(shift.scheduleBedtimeMinutes))]
            action = .moveBedtime(shift.bedtimeMinutes)
            decline = Self.keep(shift.scheduleBedtimeMinutes)
        case .weekWake(.shift(let direction, let wake, let bedtime)):
            say(nil, direction == .earlier ? "planhint.week_wake_earlier_body" : "planhint.week_wake_later_body")
            rows = [Self.exact("schedule.wake", SleepPlanText.clock(wake)),
                    Self.exact("schedule.bedtime", SleepPlanText.clock(bedtime))]
            action = .moveBoth(wake: wake, bedtime: bedtime)
            decline = "planhint.keep_both".l
        case .weekWake(.spread):
            // A note only: there is no one time to move to.
            say(nil, "planhint.wake_varied_body")
        case .bedtimeAdvice(let advice):
            say(nil, advice.direction == .earlier ? "planhint.advice_short_night_body"
                                                  : "planhint.advice_long_night_body")
            rows = [Self.exact("planhint.suggested_bedtime_row", SleepPlanText.clock(advice.bedtimeMinutes)),
                    Self.exact("dayplan.row_in_schedule", SleepPlanText.clock(schedule.bedtimeMinutes))]
            action = .moveBedtime(advice.bedtimeMinutes)
            decline = Self.keep(schedule.bedtimeMinutes)
        }
    }

    private static func keep(_ minutes: Int) -> String {
        ReportFormat.sentence("planhint.keep_time_fmt".l, value: SleepPlanText.clock(minutes))
    }

    // MARK: Rows

    private static func exact(_ label: String, _ value: String) -> Row {
        Row(label: label.l, value: .figure(SpokenText(value)))
    }

    private static func planned(_ label: String, at minutes: Int) -> Row {
        Row(label: label.l, value: .figure(SleepPlanText.plannedTime(minutes)))
    }

    private static func planned(_ label: String, length minutes: Int) -> Row {
        Row(label: label.l, value: .figure(SleepPlanText.plannedLength(minutes)))
    }

    private static func change(_ label: String, from before: SpokenText, to now: SpokenText) -> Row {
        Row(label: label.l,
            value: .change(before: ReportFormat.sentence("newage.before_fmt".l, value: before.shown),
                           now: ReportFormat.sentence("newage.now_fmt".l, value: now.shown),
                           spoken: ReportFormat.sentence("newage.a11y_change_fmt".l,
                                                         values: [label.l, before.spoken, now.spoken])))
    }
}

extension SleepNotice {
    /// One per notice, and per kind of hint.
    var id: String {
        switch self {
        case .scheduleMisfit: "fit"
        case .checkSchedule: "schedule"
        case .newAge: "newAge"
        case .lapse: "lapse"
        case .addSleeps: "missing"
        case .hint(let hint): hint.kind.rawValue
        }
    }
}
