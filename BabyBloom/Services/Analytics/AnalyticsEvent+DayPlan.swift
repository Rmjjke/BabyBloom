import Foundation

// MARK: - Day plan

extension AnalyticsEvent {

    /// One use of the day plan: which state, choice or screen, never a time, a
    /// figure or a name.
    ///
    /// Each of these happens at a moment of the baby's care — the card's state
    /// at 3:00, a sleep logged, a question after a stop — so none is sent when
    /// it happens: an event with its own time under a persistent id would
    /// rebuild the care timeline `daily_activity` exists to avoid. The facade
    /// keeps each distinct use of a local day and sends it the next day,
    /// stamped at noon of that day and outside any session.
    enum DayPlanUse: Hashable, Codable, Sendable {
        case cardSeen(CardState)
        case homeSleepLogged(HomeLog)
        case questionAnswered(QuestionTopic, QuestionAnswer)
        case hintDismissed(HintKind, HintDismissal)
        case scheduleChanged(ScheduleField, ScheduleSource)
        case reminderSwitched(ReminderKind, isOn: Bool)
        case planOpened(PlanEntry)
        case feedingLineShown(FeedingLineKind)
        // 1.6: the fitted plan, the history's parts and their settings.
        case stripSeen(StripStep)
        case fitSwitched(isOn: Bool)
        case weekHintShown(WeekHint)
        case weekHintTapped(WeekHint, WeekHintButton)
        case tomorrowSeen
        case energySeen(EnergyState)
        case rhythmPartOpened(RhythmPart)
        case trendsSeen(TrendsPeriod)
        case napTimesSaved(NapTimesChange)
        case timeEntryChosen(TimeEntryChoice)
        case ageFormatChosen(AgeFormatChoice)
        case widgetSleepLogged(HomeLog)

        var name: Name {
            switch self {
            case .cardSeen:          return .sleepCardStateSeen
            case .homeSleepLogged:   return .homeSleepLogged
            case .questionAnswered:  return .sleepQuestionAnswered
            case .hintDismissed:     return .sleepHintDismissed
            case .scheduleChanged:   return .sleepScheduleChanged
            case .reminderSwitched:  return .sleepReminderSwitched
            case .planOpened:        return .dayPlanOpened
            case .feedingLineShown:  return .nextFeedingShown
            case .stripSeen:         return .planStripSeen
            case .fitSwitched:       return .planFitSwitched
            case .weekHintShown:     return .sleepHintShown
            case .weekHintTapped:    return .sleepHintTapped
            case .tomorrowSeen:      return .planTomorrowSeen
            case .energySeen:        return .energySeen
            case .rhythmPartOpened:  return .rhythmPartOpened
            case .trendsSeen:        return .sleepTrendsSeen
            case .napTimesSaved:     return .myScheduleSaved
            case .timeEntryChosen:   return .timeEntryChosen
            case .ageFormatChosen:   return .ageFormatChosen
            case .widgetSleepLogged: return .widgetSleepLogged
            }
        }

        var properties: [Key: AnalyticsValue] {
            switch self {
            case .cardSeen(let state):
                return [.state: .token(state)]
            case .homeSleepLogged(let action):
                return [.action: .token(action)]
            case .questionAnswered(let topic, let answer):
                return [.topic: .token(topic), .answer: .token(answer)]
            case .hintDismissed(let hint, let how):
                return [.hint: .token(hint), .how: .token(how)]
            case .scheduleChanged(let field, let source):
                return [.field: .token(field), .source: .token(source)]
            case .reminderSwitched(let reminder, let isOn):
                return [.reminder: .token(reminder), .on: .bool(isOn)]
            case .planOpened(let entry):
                return [.from: .token(entry)]
            case .feedingLineShown(let line):
                return [.line: .token(line)]
            case .stripSeen(let step):
                return [.step: .token(step)]
            case .fitSwitched(let isOn):
                return [.on: .bool(isOn)]
            case .weekHintShown(let hint):
                return [.hint: .token(hint)]
            case .weekHintTapped(let hint, let button):
                return [.hint: .token(hint), .button: .token(button)]
            case .tomorrowSeen:
                return [:]
            case .energySeen(let state):
                return [.state: .token(state)]
            case .rhythmPartOpened(let part):
                return [.part: .token(part)]
            case .trendsSeen(let period):
                return [.period: .token(period)]
            case .napTimesSaved(let change):
                return [.action: .token(change)]
            case .timeEntryChosen(let choice):
                return [.choice: .token(choice)]
            case .ageFormatChosen(let choice):
                return [.choice: .token(choice)]
            case .widgetSleepLogged(let action):
                return [.action: .token(action)]
            }
        }
    }

    // Own ids, decoupled from the code's names like `OnboardingPage`: renaming
    // a case in code must not split a chart in the dashboard. Each init is
    // exhaustive, so a new state or kind does not compile without an id.

    /// The Home card's state, one of `SleepCard.State`.
    enum CardState: String, AnalyticsToken, Codable {
        case toppingUp = "topping_up"
        case sleepRunning = "sleep_running"
        case empty
        case nightWaking = "night_waking"
        case earlyMorning = "early_morning"
        case nightNotLogged = "night_not_logged"
        case dayNotStarted = "day_not_started"
        case nightOnly = "night_only"
        case seemsNotLogged = "seems_not_logged"
        case gettingAcquainted = "getting_acquainted"
        case timeToSleep = "time_to_sleep"
        case justWoke = "just_woke"
        case soon
        case nextSleep = "next_sleep"

        init(_ state: SleepCard.State) {
            switch state {
            case .toppingUp:         self = .toppingUp
            case .sleepRunning:      self = .sleepRunning
            case .empty:             self = .empty
            case .nightWaking:       self = .nightWaking
            case .earlyMorning:      self = .earlyMorning
            case .nightNotLogged:    self = .nightNotLogged
            case .dayNotStarted:     self = .dayNotStarted
            case .nightOnly:         self = .nightOnly
            case .seemsNotLogged:    self = .seemsNotLogged
            case .gettingAcquainted: self = .gettingAcquainted
            case .timeToSleep:       self = .timeToSleep
            case .justWoke:          self = .justWoke
            case .soon:              self = .soon
            case .nextSleep:         self = .nextSleep
            }
        }
    }

    /// The Home card's "Fell Asleep" or "Woke Up", with the time now or one
    /// picked in its sheet.
    enum HomeLog: String, AnalyticsToken, Codable {
        case fellAsleep = "fell_asleep"
        case wokeUp = "woke_up"
    }

    enum QuestionTopic: String, AnalyticsToken, Codable {
        case start, type, wake, early, midnight

        init(_ topic: SleepQuestions.Question.Topic) {
            switch topic {
            case .start:    self = .start
            case .type:     self = .type
            case .wake:     self = .wake
            case .early:    self = .early
            case .midnight: self = .midnight
            }
        }
    }

    /// A time question answered with the time the record had, or with
    /// another; a type question with nap or night. Never the time itself.
    enum QuestionAnswer: String, AnalyticsToken, Codable {
        case timeKept = "time_kept"
        case timeChanged = "time_changed"
        case nap, night
    }

    enum HintKind: String, AnalyticsToken, Codable {
        case earlyBedtime = "early_bedtime"
        case awakeLong = "awake_long"
        case napCountMisfit = "nap_count_misfit"
        case shortNight = "short_night"
        case shortNap = "short_nap"
        case napCountChanged = "nap_count_changed"
        case sleepingLonger = "sleeping_longer"
        case bedtimeMoved = "bedtime_moved"
        case fewerNaps = "fewer_naps"
        case weekBedtime = "week_bedtime"
        case weekWake = "week_wake"
        case bedtimeAdvice = "bedtime_advice"

        init(_ kind: SleepHint.Kind) {
            switch kind {
            case .earlyBedtime:    self = .earlyBedtime
            case .awakeLong:       self = .awakeLong
            case .napCountMisfit:  self = .napCountMisfit
            case .shortNight:      self = .shortNight
            case .shortNap:        self = .shortNap
            case .napCountChanged: self = .napCountChanged
            case .sleepingLonger:  self = .sleepingLonger
            case .bedtimeMoved:    self = .bedtimeMoved
            case .fewerNaps:       self = .fewerNaps
            case .weekBedtime:     self = .weekBedtime
            case .weekWake:        self = .weekWake
            case .bedtimeAdvice:   self = .bedtimeAdvice
            }
        }
    }

    /// "Hide for Today" or "Don't Show Again".
    enum HintDismissal: String, AnalyticsToken, Codable {
        case today
        case forGood = "for_good"
    }

    enum ScheduleField: String, AnalyticsToken, Codable {
        case wake, bedtime, naps
    }

    /// The schedule screen, Home's "Move Bedtime", or the onboarding's
    /// schedule page.
    enum ScheduleSource: String, AnalyticsToken, Codable {
        case schedule, home, onboarding
    }

    /// The three plan reminders, and any of the parent's own.
    enum ReminderKind: String, AnalyticsToken, Codable {
        case beforeNap = "before_nap"
        case beforeBedtime = "before_bedtime"
        case beforeWake = "before_wake"
        case own

        init(_ kind: SleepPlanDeviceSettings.ReminderKind) {
            switch kind {
            case .beforeNap:     self = .beforeNap
            case .beforeBedtime: self = .beforeBedtime
            case .beforeWake:    self = .beforeWake
            }
        }
    }

    /// The card's "Day Plan" row on Home, or the Sleep tab's.
    enum PlanEntry: String, AnalyticsToken, Codable {
        case home, sleep
    }

    /// The forecast still ahead, or the last feeding once it is due.
    enum FeedingLineKind: String, AnalyticsToken, Codable {
        case next, last

        init(_ line: FeedingLine) {
            switch line {
            case .next: self = .next
            case .last: self = .last
            }
        }
    }
}

// MARK: - 1.6

extension AnalyticsEvent {

    /// The fitted plan's strip: how many of its three full days are counted.
    /// Words, not digits, so the ids stay snake case like the others.
    enum StripStep: String, AnalyticsToken, Codable {
        case zero, one, two, three

        init?(filled: Int) {
            switch filled {
            case 0: self = .zero
            case 1: self = .one
            case 2: self = .two
            case 3: self = .three
            default: return nil
            }
        }
    }

    /// The four hints read from the week's history; nil for the others,
    /// which report only their dismissal.
    enum WeekHint: String, AnalyticsToken, Codable {
        case fewerNaps = "fewer_naps"
        case weekBedtime = "week_bedtime"
        case weekWake = "week_wake"
        case bedtimeAdvice = "bedtime_advice"

        init?(_ kind: SleepHint.Kind) {
            switch kind {
            case .fewerNaps:     self = .fewerNaps
            case .weekBedtime:   self = .weekBedtime
            case .weekWake:      self = .weekWake
            case .bedtimeAdvice: self = .bedtimeAdvice
            case .earlyBedtime, .awakeLong, .napCountMisfit, .shortNight, .shortNap, .napCountChanged,
                 .sleepingLonger, .bedtimeMoved:
                return nil
            }
        }
    }

    /// The hint's own button (move the bedtime, set the naps), or its "No".
    enum WeekHintButton: String, AnalyticsToken, Codable {
        case action
        case no
    }

    /// Baby's energy as the plan shows it: the zones while awake, asleep,
    /// or past the day.
    enum EnergyState: String, AnalyticsToken, Codable {
        case zones, sleeping, past

        init(_ kind: DayPlanEnergy.Kind) {
            switch kind {
            case .zones:    self = .zones
            case .sleeping: self = .sleeping
            case .past:     self = .past
            }
        }
    }

    /// The Rhythm screen's parts: the day-by-day feed, trends, Day rhythm.
    enum RhythmPart: String, AnalyticsToken, Codable {
        case days, trends
        case dayRhythm = "day_rhythm"

        init(_ part: RhythmView.Part) {
            switch part {
            case .days:      self = .days
            case .trends:    self = .trends
            case .dayRhythm: self = .dayRhythm
            }
        }
    }

    enum TrendsPeriod: String, AnalyticsToken, Codable {
        case week, month
        case sixMonths = "six_months"
        case year

        init(_ period: SleepTrends.Period) {
            switch period {
            case .week:      self = .week
            case .month:     self = .month
            case .sixMonths: self = .sixMonths
            case .year:      self = .year
            }
        }
    }

    /// My schedule's nap times: one fixed or moved, or fewer fixed than
    /// before (one cleared, or all). Never which time or how many.
    enum NapTimesChange: String, AnalyticsToken, Codable {
        case fixed, cleared
    }

    enum TimeEntryChoice: String, AnalyticsToken, Codable {
        case wheels, keypad

        init(_ entry: TimeEntry) {
            switch entry {
            case .wheels: self = .wheels
            case .keypad: self = .keypad
            }
        }
    }

    enum AgeFormatChoice: String, AnalyticsToken, Codable {
        case automatic
        case monthsDays = "months_days"
        case monthsDecimal = "months_decimal"

        init(_ format: AgeFormat) {
            switch format {
            case .automatic:     self = .automatic
            case .monthsDays:    self = .monthsDays
            case .monthsDecimal: self = .monthsDecimal
            }
        }
    }

    /// A Premium part's locked card, tapped to the paywall. Sent at once,
    /// as the paywall it opens is: a purchase step, not a moment of care.
    enum LockedEntry: String, AnalyticsToken {
        case plan, trends
        case dayRhythm = "day_rhythm"
    }
}

/// Where a screen records a use of the day plan. The facade keeps it for the
/// next day's report; tests put a spy here, as the app's own facade is a
/// no-op in the test host.
@MainActor
enum DayPlanUsage {
    static var record: @MainActor (AnalyticsEvent.DayPlanUse) -> Void = { Analytics.shared.noteDayPlan($0) }
}
