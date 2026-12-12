import Foundation

/// The next-sleep card as it is shown: the words and values of its state.
/// A planned value is rounded and has "≈"; a logged time is exact.
struct SleepCardContent: Equatable {
    enum Layout: Equatable {
        /// A sleep runs: the title beside its timer.
        case asleep
        /// The next sleep's time, large.
        case next
        /// Something to settle first. No large number: it would claim what
        /// the app does not know.
        case settle
        case empty
    }

    /// A value under its label: the large one, or a row's.
    struct Value: Equatable {
        let label: String
        let value: SpokenText
    }

    enum Action: Equatable {
        /// The type the add sheet opens on.
        case addSleep(SleepEntry.SleepType)
        /// The named record's: another can be the last one by the tap.
        case changeToNight(UUID)
        case putDown

        var title: String {
            switch self {
            case .addSleep: return "sheet.add_sleep".l
            case .changeToNight: return "sleepcheck.midnight_change".l
            case .putDown: return "nextsleep.put_down_now".l
            }
        }

        /// What a tap does, above the button; only where its name cannot say it.
        var explanation: String? {
            self == .putDown ? "nextsleep.put_down_now_body".l : nil
        }
    }

    let layout: Layout
    let title: String
    var hero: Value?
    var line: SpokenText?
    var rows: [Value] = []
    var action: Action?

    /// - Parameter girl: the baby's, for the titles that agree with it.
    init(_ now: SleepNow, schedule: SleepSchedule, girl: Bool? = nil) {
        let card = now.card
        let soft = card.weakEvidence
        let last = now.today.lastFinished

        switch card.state {
        case .sleepRunning, .toppingUp:
            layout = .asleep
            title = SleepPlanText.sleepingTitle(nightContinues: card.state == .toppingUp)
            switch now.figures.asleep {
            case .plannedEnd(let minutes)?:
                line = Self.line("nextsleep.planned_end_fmt", SleepPlanText.plannedTime(minutes))
            case .longerBy(let minutes)?:
                line = Self.line("nextsleep.longer_fmt", SleepPlanText.plannedLength(minutes))
            case nil:
                break
            }
        case .nightWaking:
            layout = .settle
            title = "nextsleep.night_awake".l
            line = SpokenText("nextsleep.night_awake_body".l)
            rows = Self.wake("nextsleep.row_woke_up", last)
        case .earlyMorning:
            layout = .settle
            title = "nextsleep.early_wake".l
            rows = Self.wake("nextsleep.row_woke_up", last)
                + [Value(label: "dayplan.row_in_schedule".l,
                         value: SpokenText(SleepPlanText.clock(schedule.wakeMinutes)))]
        case .seemsNotLogged:
            layout = .settle
            title = "nextsleep.sleep_missing".l
            line = SpokenText("nextsleep.sleep_missing_body".l)
            rows = Self.wake("nextsleep.row_last_wake", last)
            action = .addSleep(.nap)
        case .dayNotStarted:
            layout = .settle
            title = "nextsleep.day_not_started".l
            line = SpokenText("nextsleep.day_not_started_body".l)
            if let last {
                if let end = last.end {
                    rows = [Value(label: "nextsleep.row_last_sleep".l,
                                  value: SleepPlanText.clockRange(from: last.start, to: end))]
                }
                action = .changeToNight(last.id)
            }
        case .nightNotLogged:
            layout = .settle
            title = "nextsleep.night_missing".l
            line = SpokenText("nextsleep.night_missing_body".l)
            action = .addSleep(.night)
        case .empty:
            layout = .empty
            title = "nextsleep.next_sleep".l
            // Once the planned time has passed, the label names it as the
            // plan's rather than as the next sleep still ahead; no amount.
            var past = false
            if case .pastPlan? = card.line { past = true }
            hero = Self.hero(card.next, label: past ? "nextsleep.in_plan_soft" : nil)
            line = SpokenText("nextsleep.log_wake_body".l)
            action = .addSleep(.nap)
        case .nightOnly:
            layout = .next
            title = "sleep.type.night".l
            hero = Self.hero(card.next)
            line = SpokenText("nextsleep.night_only_body".l)
        case .gettingAcquainted:
            // This text stands where the other states have the time line.
            layout = .next
            title = "nextsleep.first_day".l
            var past = false
            if case .pastPlan? = card.line { past = true }
            // Once the planned time has passed, the explanation would leave a
            // past time reading as still ahead: the ordinary texts say how
            // late it is, as "time to sleep" does; the softer ones name the
            // time as the plan's and give no amount.
            hero = Self.hero(card.next, label: past && soft ? "nextsleep.in_plan_soft" : "nextsleep.next_sleep")
            line = past && !soft ? Self.timeLine(card.line) : SpokenText("nextsleep.first_day_body".l)
        case .timeToSleep:
            layout = .next
            title = (soft ? "nextsleep.time_to_sleep_soft" : "nextsleep.time_to_sleep").l
            hero = Self.hero(card.next, label: soft ? "nextsleep.in_plan_soft" : nil)
            line = soft ? nil : Self.timeLine(card.line)
        case .justWoke, .soon, .nextSleep:
            layout = .next
            switch card.state {
            case .justWoke: title = L.gendered("nextsleep.woke_recently", girl: girl)
            case .soon: title = (soft ? "nextsleep.sleep_soon_soft" : "nextsleep.sleep_soon").l
            default: title = "nextsleep.next_sleep".l
            }
            hero = Self.hero(card.next)
            line = Self.timeLine(card.line)
        }
        if card.offersPutDown { action = .putDown }
    }

    private static func hero(_ next: SleepDayPlan.NextSleep?, label: String? = nil) -> Value? {
        switch next {
        case .nap(let start, _)?:
            return Value(label: (label ?? "nextsleep.planned_nap").l, value: SleepPlanText.plannedTime(start))
        case .night(let bedtime)?:
            return Value(label: (label ?? "nextsleep.planned_bedtime").l, value: SleepPlanText.plannedTime(bedtime))
        case nil:
            return nil
        }
    }

    private static func timeLine(_ line: SleepCard.Line?) -> SpokenText? {
        switch line {
        case .inMinutes(let minutes)?:
            return Self.line("nextsleep.in_amount_fmt", SleepPlanText.plannedLength(minutes))
        case .soon?:
            return SpokenText("nextsleep.soon".l)
        case .pastPlan(let minutes)?:
            return Self.line("nextsleep.after_planned_fmt", SleepPlanText.plannedLength(minutes))
        case nil:
            return nil
        }
    }

    private static func line(_ key: String, _ value: SpokenText) -> SpokenText {
        SpokenText(ReportFormat.sentence(key.l, value: value.shown),
                   spoken: ReportFormat.sentence(key.l, value: value.spoken))
    }

    private static func wake(_ label: String, _ last: SleepPiece?) -> [Value] {
        guard let end = last?.end else { return [] }
        return [Value(label: label.l, value: SpokenText(SleepPlanText.clock(end)))]
    }
}
