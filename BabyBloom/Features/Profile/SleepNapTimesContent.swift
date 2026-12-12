import Foundation

/// What the Nap Times section shows for the schedule on screen: one row per
/// nap edge, the no-answer row and the footer. Read from the edit alone, so
/// a test reads what the parent sees.
struct SleepNapTimesContent: Equatable {
    struct Row: Equatable, Identifiable {
        enum Value: Equatable {
            /// The plan's time, or nil while there is none to read ("—").
            case free(Int?)
            /// The parent's, with what its field offers.
            case fixed(Int, range: ClosedRange<Int>)
        }

        let point: Int
        let value: Value

        var id: Int { point }
        var nap: Int { point / 2 + 1 }
        var isStart: Bool { point % 2 == 0 }

        var label: String {
            String(format: (isStart ? "schedule.mine.start_fmt" : "schedule.mine.end_fmt").l, nap)
        }

        /// `schedule.mine.<nap>.start|end`.
        var identifier: String { "schedule.mine.\(nap).\(isStart ? "start" : "end")" }

        var isFixed: Bool {
            if case .fixed = value { return true }
            return false
        }

        /// A free row offers Set only while it has a value.
        var canSet: Bool {
            if case .free(let minutes) = value { return minutes != nil }
            return false
        }

        var shown: SpokenText {
            switch value {
            case .free(let minutes?):
                let clock = SleepPlanText.clock(minutes)
                return SpokenText("≈ " + clock, spoken: clock)
            case .free(nil):
                return SpokenText("—", spoken: "schedule.mine.not_set_a11y".l)
            case .fixed(let minutes, _):
                return SpokenText(SleepPlanText.clock(minutes))
            }
        }
    }

    /// The no-answer row: the time to free and the words of its button.
    struct NoFit: Equatable {
        let point: Int

        var button: String {
            String(format: (point % 2 == 0 ? "schedule.mine.clear_start_fmt" : "schedule.mine.clear_end_fmt").l,
                   point / 2 + 1)
        }
    }

    let rows: [Row]
    let noFit: NoFit?
    let showsClearAll: Bool
    /// The section's own line, then the held line or the fit line.
    let footer: [String]

    /// nil where the section is absent: the 1.6 flag off, no naps, or past
    /// the table.
    init?(_ edit: SleepScheduleEdit) {
        let points = edit.napTimePoints
        guard SleepSchedule.fixedTimesOffered, points > 0, !edit.plan.isNightOnly || edit.shown.hasFixedTimes else { return nil }
        let state = edit.napTimesState
        rows = (0..<points).map { point in
            if let minutes = edit.fixedNapTime(point) {
                return Row(point: point, value: .fixed(minutes, range: edit.napTimeRange(point)))
            }
            return Row(point: point, value: .free(edit.planNapTime(point)))
        }
        if case .noAnswer(let point) = state {
            noFit = NoFit(point: point)
        } else {
            noFit = nil
        }
        showsClearAll = edit.shown.hasFixedTimes
        var footer = ["schedule.mine.footer".l]
        switch state {
        case .noAnswer where edit.isHeld: footer.append("schedule.fit_not_saved".l)
        case .noPlan: footer.append("schedule.mine.fit_line".l)
        case .noAnswer, .plan: break
        }
        self.footer = footer
    }

    /// The first free row whose value is not what it was, a dash included:
    /// VoiceOver says it.
    func firstMoved(since before: SleepNapTimesContent?) -> Row? {
        guard let before else { return nil }
        return rows.first { row in
            guard case .free(let now) = row.value else { return false }
            guard let old = before.rows.first(where: { $0.point == row.point }) else { return true }
            if case .free(let was) = old.value { return was != now }
            return false
        }
    }

    /// What VoiceOver says when a change leaves no answer: the row only
    /// appears, and every free value turns to a dash at once.
    func noFitNews(since before: SleepNapTimesContent?) -> String? {
        guard noFit != nil, before?.noFit == nil else { return nil }
        let lines = ["schedule.mine.no_fit".l] + (footer.contains("schedule.fit_not_saved".l)
            ? ["schedule.fit_not_saved".l] : [])
        return lines.joined(separator: " ")
    }
}
