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

/// Where a screen records a use of the day plan. The facade keeps it for the
/// next day's report; tests put a spy here, as the app's own facade is a
/// no-op in the test host.
@MainActor
enum DayPlanUsage {
    static var record: @MainActor (AnalyticsEvent.DayPlanUse) -> Void = { Analytics.shared.noteDayPlan($0) }
}
