import Foundation

/// The day-plan screen as it is shown: the words of `SleepPlanList`, with the
/// card's own title, line, rows and action where the screen repeats them, so
/// both say the same. A planned value is rounded once and has "≈"; a logged
/// one is exact.
struct DayPlanContent: Equatable {
    typealias Value = SleepCardContent.Value

    /// A part of the top section, in order.
    enum Part: Equatable {
        case title(String)
        case value(Value)
        case text(SpokenText)
    }

    struct Top: Equatable {
        /// "Now", or the card's title when the next sleep is due.
        let header: String
        let parts: [Part]
    }

    enum Row: Equatable {
        case sleep(type: String, time: SpokenText, duration: SpokenText?, inSchedule: Value?)
        case awake(label: String, value: SpokenText)
    }

    struct Note: Equatable {
        let id: String
        let text: String
    }

    /// "Day sleep" and "Usual at this age", then the sentence once the night
    /// has begun.
    struct Balance: Equatable {
        let rows: [Value]
        let sentence: String?
    }

    /// How much the fitted plan knows, while fewer than 3 full days are
    /// counted: the days filled, then one or two texts.
    struct Strip: Equatable {
        let filled: Int
        let texts: [String]
    }

    /// One step of "How the Plan Works".
    struct Step: Equatable {
        let id: SleepPlanStep
        let title: String
        let body: SpokenText
    }

    let notes: [Note]
    /// The day that ended; nil while it has not.
    let summary: [Value]?
    let summaryNote: String?
    let top: Top?
    /// The card's own action, under the top section, or under the notes
    /// when there is none.
    let action: SleepCardContent.Action?
    let next: [Row]
    let done: [Row]
    /// Shown only while the parent has the switch on.
    let balance: Balance?
    /// First on the screen; never with the mark, and neither at night only:
    /// with no naps there is nothing to fit.
    let strip: Strip?
    let showsMark: Bool
    /// Tomorrow's plan, every value planned; nil before noon and where it is
    /// not drawn.
    let tomorrow: [Row]?
    /// The locked card in Tomorrow's place, at any hour: Premium is known not
    /// to be held.
    let locked: Bool

    /// The screen's content: the fit's parts follow the reading's mode.
    /// Tomorrow is drawn only once Premium is known to be held, its lock only
    /// once it is known not to be; while not known, neither.
    /// - Parameter premium: nil while not known, or with the release off.
    init(_ reading: HomeSleepModel.Reading, premium: Bool?) {
        self.init(reading.list, card: reading.card, fit: reading.fitStatus,
                  tomorrow: premium == true ? reading.tomorrow : nil, locked: premium == false)
    }

    /// - Parameters:
    ///   - fit: what the reading says of the fit; nil in the table's mode.
    ///   - tomorrow: tomorrow's plan where the screen draws it.
    ///   - locked: the locked card is drawn in Tomorrow's place.
    init(_ list: SleepPlanList, card: SleepCardContent, fit: SleepFitStatus? = nil,
         tomorrow: SleepBasePlan? = nil, locked: Bool = false) {
        notes = list.notes.map { note in
            switch note {
            case .logWake, .nightOnly: return Note(id: "dayplan.note.reason", text: card.line?.shown ?? "")
            case .missing: return Note(id: "dayplan.note.reason", text: "dayplan.note_missing".l)
            case .soft: return Note(id: "dayplan.note.soft", text: "dayplan.note_soft".l)
            }
        }
        if let summary = list.summary {
            var rows = [Value(label: "schedule.naps".l, value: SpokenText("\(summary.naps.count)")),
                        Value(label: "dayplan.day_sleep".l,
                              value: SpokenText(DurationText.minutes(summary.daySleepMinutes)))]
            if let awake = summary.awakeMinutes {
                rows.append(Value(label: "dayplan.time_awake".l, value: SpokenText(DurationText.minutes(awake))))
            }
            self.summary = rows
            summaryNote = summary.countsLoggedOnly ? "dayplan.summary_note".l : nil
        } else {
            (summary, summaryNote) = (nil, nil)
        }
        top = list.top.map { Self.top($0, state: list.state, card: card) }
        action = card.action
        next = list.next.map(Self.row)
        done = list.done.map(Self.row)
        balance = list.balance.map(Self.balance)
        let fit = list.state == .nightOnly ? nil : fit
        strip = fit?.strip.map(Self.strip)
        showsMark = fit?.showsMark ?? false
        self.tomorrow = tomorrow.map(Self.rows)
        self.locked = locked
    }

    private static func strip(_ strip: SleepFitStatus.Strip) -> Strip {
        switch strip {
        case .logSleeps:
            return Strip(filled: 0, texts: ["dayplan.strip_start".l])
        case .counted(let days):
            // The second text only on the last step: the plan is still
            // approximate however close it is to counting.
            let counted = PluralFamily.dayPlanStripCounted.text(days)
            return Strip(filled: days, texts: days == SleepFitStatus.stripDays - 1
                         ? [counted, "dayplan.strip_approx".l] : [counted])
        }
    }

    /// The wake, then each window and its nap, the last window and the
    /// night. The wake is planned too: tomorrow's real wake is not known.
    private static func rows(_ plan: SleepBasePlan) -> [Row] {
        var rows: [Row] = [.awake(label: "schedule.wake".l, value: SleepPlanText.plannedTime(plan.wakeMinutes))]
        for (index, window) in plan.windows.enumerated() {
            rows.append(.awake(label: "dayplan.time_awake".l, value: SleepPlanText.plannedLength(window.minutes)))
            if plan.naps.indices.contains(index) {
                rows.append(row(.nap(start: plan.naps[index].start, end: plan.naps[index].end, planned: true)))
            }
        }
        rows.append(.sleep(type: "sleep.type.night".l, time: SleepPlanText.plannedTime(plan.bedtimeMinutes),
                           duration: nil, inSchedule: nil))
        return rows
    }

    private static func balance(_ balance: SleepPlanList.Balance) -> Balance {
        // Each end held together, so the range breaks only after its dash.
        let low = ReportFormat.glued(DurationText.minutes(balance.usual.lowerBound))
        let high = ReportFormat.glued(DurationText.minutes(balance.usual.upperBound))
        let usual = SpokenText(String(format: "dayplan.range_fmt".l, low, high),
                               spoken: String(format: "dayplan.a11y_span_fmt".l, low, high))
        let sentence = balance.result.map { result -> String in
            if balance.soft { return "dayplan.balance_soft".l }
            switch result {
            case .above: return "dayplan.balance_above".l
            case .below: return "dayplan.balance_below".l
            case .within: return "dayplan.balance_within".l
            }
        }
        return Balance(rows: [Value(label: "dayplan.day_sleep".l,
                                    value: SpokenText(DurationText.minutes(balance.daySleepMinutes))),
                              Value(label: "dayplan.balance_usual".l, value: usual)],
                       sentence: sentence)
    }

    /// The sheet's steps, in order, the guide line last. The two values a
    /// step names are the engine's own: the hours in which a sleep typed as
    /// night reads as a nap, and the earliest bedtime the plan moves to.
    /// The fit's step and its word on earlier records show only while the
    /// plan is fitted, where the mark may show.
    static func howSteps(mode: SleepPlanMode) -> [Step] {
        SleepPlanStep.allCases.filter { mode == .fitted || $0 != .fitted }.map { step in
            let body: SpokenText
            switch step {
            case .earlier where mode == .fitted:
                body = SpokenText("dayplan.how.earlier_body_fitted".l)
            case .records:
                let hours = SleepPlanText.clockRange(SleepDays.afternoonNapStartHour * 60
                                                     ... SleepDays.afternoonNapEndHour * 60)
                body = SpokenText(String(format: step.bodyKey.l, hours.shown),
                                  spoken: String(format: step.bodyKey.l, hours.spoken))
            case .bedtime:
                body = SpokenText(String(format: step.bodyKey.l, SleepPlanText.clock(SleepDayRules.earliestBedtimeMinutes)))
            case .rounding:
                body = SpokenText(step.bodyKey.l, spoken: "dayplan.how.a11y_rounding_body".l)
            default:
                body = SpokenText(step.bodyKey.l)
            }
            return Step(id: step, title: step.titleKey.l, body: body)
        }
    }

    private static func top(_ top: SleepPlanList.Top, state: SleepCard.State, card: SleepCardContent) -> Top {
        let now = "dayplan.now".l
        let line = card.line.map(Part.text)
        switch top {
        case .asleep(let night, let start):
            // The topping-up title says the night goes on; the other names the sleep.
            let title = state == .toppingUp ? card.title : (night ? "sleep.type.night" : "sleep.type.nap").l
            return Top(header: now, parts: [.title(title),
                                            .value(Value(label: "dayplan.row_fell_asleep".l,
                                                         value: SpokenText(SleepPlanText.clock(start))))]
                       + [line].compactMap { $0 })
        case .settle:
            return Top(header: now, parts: [.title(card.title)] + [line].compactMap { $0 } + card.rows.map(Part.value))
        case .timeToSleep(let next, let length):
            var parts: [Part] = []
            if case .night = next {
                parts.append(.title("sleep.type.night".l))
            } else {
                parts.append(.title("sleep.type.nap".l))
            }
            if let hero = card.hero { parts.append(.value(hero)) }
            if let length { parts.append(.text(SleepPlanText.plannedLength(length))) }
            return Top(header: card.title, parts: parts + [line].compactMap { $0 })
        case .awake(let wokeUp, let planned):
            var parts = wake(wokeUp)
            if let planned {
                parts.append(.value(Value(label: "dayplan.planned_awake".l, value: SleepPlanText.plannedLength(planned))))
            }
            return Top(header: now, parts: parts)
        case .firstDay(let wokeUp):
            return Top(header: now, parts: wake(wokeUp) + [line].compactMap { $0 })
        }
    }

    private static func wake(_ date: Date?) -> [Part] {
        date.map { [.value(Value(label: "nextsleep.row_woke_up".l, value: SpokenText(SleepPlanText.clock($0))))] } ?? []
    }

    private static func row(_ entry: SleepPlanList.Entry) -> Row {
        switch entry {
        case .awake(let minutes, let planned):
            return .awake(label: "dayplan.time_awake".l,
                          value: planned ? SleepPlanText.plannedLength(minutes) : SpokenText(DurationText.minutes(minutes)))
        case .nap(let start, let end?, true):
            // The length is the shown range's, so the row never disagrees with itself.
            let length = SleepPlanRounding.rounded(end) - SleepPlanRounding.rounded(start)
            return .sleep(type: "sleep.type.nap".l, time: SleepPlanText.plannedRange(.init(start: start, end: end)),
                          duration: SleepPlanText.plannedLength(length), inSchedule: nil)
        case .nap(let start, nil, _):
            return .sleep(type: "sleep.type.nap".l, time: SleepPlanText.plannedTime(start), duration: nil,
                          inSchedule: nil)
        case .nap(let start, let end?, false):
            return .sleep(type: "sleep.type.nap".l, time: SleepPlanText.clockRange(start...max(start, end)),
                          duration: SpokenText(DurationText.minutes(end - start)), inSchedule: nil)
        case .night(let bedtime, let schedule):
            return .sleep(type: "sleep.type.night".l, time: SleepPlanText.plannedTime(bedtime), duration: nil,
                          inSchedule: schedule.map {
                              Value(label: "dayplan.row_in_schedule".l, value: SpokenText(SleepPlanText.clock($0)))
                          })
        }
    }
}
