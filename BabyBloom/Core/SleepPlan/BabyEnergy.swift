import Foundation

/// "Baby's energy": the wake window under way, cut into zones by its length.
/// Only the zone edges are data, so it is drawn as a bar, never as a curve.
///
/// Pure, and read from the same `SleepNow` as the card and the day-plan
/// screen: the window is the plan's own (fitted or by the table, whichever
/// the reading resolved), so the bar and "Planned time awake" never disagree.
/// Times are minutes from today's midnight.
struct BabyEnergy: Equatable, Sendable {
    enum Zone: String, Equatable, Sendable {
        case calm
        case play
        case windDown = "wind_down"
    }

    struct Segment: Equatable, Sendable {
        let zone: Zone
        let start: Int
        let end: Int

        var minutes: Int { end - start }
    }

    /// What the day-plan screen shows; `read` gives nil where it shows nothing.
    enum Reading: Equatable, Sendable {
        case zones(BabyEnergy)
        /// A sleep runs: one line, no bar.
        case sleeping
        /// The window's planned end has passed: one line, no bar.
        case past
    }

    // The zones' rules: a share of the window, held between two lengths.
    static let calmShare = 0.2
    static let calmLeast = 10
    static let calmMost = 30
    static let windDownShare = 0.3
    static let windDownLeast = 15
    static let windDownMost = 30
    /// The evening's wind-down may run longer: the night needs more settling.
    static let windDownMostBeforeNight = 45
    /// A shorter middle is no time to play: the window has two zones.
    static let playLeast = 20
    /// With two zones, calm start never takes more than this share, so a very
    /// short window still has room to wind down.
    static let twoZoneCalmShareMost = 0.4

    let window: SleepBasePlan.Slot
    /// In time order; two or three, together the whole window.
    let segments: [Segment]
    /// Now, held inside the window.
    let nowMinutes: Int

    /// The zone now is in; the last one at the window's end.
    var current: Segment {
        segments.first { nowMinutes < $0.end } ?? segments[segments.count - 1]
    }

    /// The card's states decide; the plan gives the window.
    static func read(_ now: SleepNow) -> Reading? {
        var state = now.card.state
        if state == .gettingAcquainted {
            // The first day keeps the state underneath, an overdue window included.
            state = SleepCard.planState(plan: now.plan, now: now.today.nowMinutes).0
        }
        switch state {
        case .sleepRunning, .toppingUp:
            return .sleeping
        case .timeToSleep:
            return .past
        case .justWoke, .soon, .nextSleep, .gettingAcquainted:
            // An abandoned day keeps the plain plan, whose window has no
            // planned end from the wake shown above it.
            guard !now.plan.abandoned, let next = now.card.next else { return nil }
            let start: Int
            let beforeNight: Bool
            switch next {
            case .nap(let minutes, _): (start, beforeNight) = (minutes, false)
            case .night(let minutes): (start, beforeNight) = (minutes, true)
            }
            let length = SleepCard.windowMinutes(before: start, plan: now.plan)
            let window = SleepBasePlan.Slot(start: start - max(0, length), end: start)
            return .zones(BabyEnergy(window: window, beforeNight: beforeNight, nowMinutes: now.today.nowMinutes))
        case .empty, .nightOnly, .nightWaking, .earlyMorning, .seemsNotLogged, .dayNotStarted, .nightNotLogged:
            return nil
        }
    }

    init(window: SleepBasePlan.Slot, beforeNight: Bool, nowMinutes: Int) {
        self.window = window
        segments = Self.zones(window: window, beforeNight: beforeNight)
        self.nowMinutes = min(max(nowMinutes, window.start), window.end)
    }

    /// The window's zones, contiguous from its start to its end.
    static func zones(window: SleepBasePlan.Slot, beforeNight: Bool) -> [Segment] {
        let length = max(0, window.minutes)
        let calm = clamp(share: calmShare, of: length, least: calmLeast, most: calmMost)
        let windDown = clamp(share: windDownShare, of: length, least: windDownLeast,
                             most: beforeNight ? windDownMostBeforeNight : windDownMost)
        let play = length - calm - windDown
        if play >= playLeast {
            let playStart = window.start + calm
            let windDownStart = playStart + play
            return [Segment(zone: .calm, start: window.start, end: playStart),
                    Segment(zone: .play, start: playStart, end: windDownStart),
                    Segment(zone: .windDown, start: windDownStart, end: window.end)]
        }
        // Calm start keeps the edge it has in a longer window; wind down
        // takes the rest, as the advice nearest the sleep matters most.
        let twoZoneCalm = min(calm, Int((Double(length) * twoZoneCalmShareMost).rounded(.down)))
        let edge = window.start + twoZoneCalm
        return [Segment(zone: .calm, start: window.start, end: edge),
                Segment(zone: .windDown, start: edge, end: window.start + length)]
    }

    private static func clamp(share: Double, of length: Int, least: Int, most: Int) -> Int {
        min(max(Int((Double(length) * share).rounded()), least), most)
    }
}
