import Foundation

/// The schedule while the parent changes it: what is stored, the times held
/// until they fit, and the pair on screen. The pickers, the fit check and the
/// preview all read it, and so can a page that stores nothing yet.
///
/// Pure: the caller stores `saved` after each change.
struct SleepScheduleEdit: Equatable, Sendable {
    enum Time: Hashable, Sendable {
        case wake, bedtime
    }

    /// What the parent chose; `nil` is the age's default, or Auto.
    struct Saved: Equatable, Sendable {
        var wakeMinutes: Int?
        var bedtimeMinutes: Int?
        var napCount: Int?
        /// The nap times as stored: -1 for a time the plan fills; `nil` with
        /// none fixed.
        var fixedNapTimes: [Int]? = nil

        subscript(time: Time) -> Int? {
            get { time == .wake ? wakeMinutes : bedtimeMinutes }
            set {
                switch time {
                case .wake: wakeMinutes = newValue
                case .bedtime: bedtimeMinutes = newValue
                }
            }
        }
    }

    /// The times a screen holds, with what was stored when it held them.
    /// Once something else is (Home's fix, the same screen in another tab),
    /// that newer choice wins.
    struct Held: Equatable, Sendable {
        var times: [Time: Int] = [:]
        var naps: NapTimes?
        var over: Saved?

        func times(over saved: Saved) -> [Time: Int] { saved == over ? times : [:] }
        func naps(over saved: Saved) -> NapTimes? { saved == over ? naps : nil }
    }

    /// The nap times on screen while they have no answer, with the count
    /// beside them.
    struct NapTimes: Equatable, Sendable {
        var napCount: Int
        /// Two per nap, start then end; nil where the plan fills the time.
        var fixed: [Int?]
        /// The time the parent changed last, while it is fixed: a time to
        /// free is looked for around it. nil after a count change or a freeing.
        var changed: Int?
    }

    /// What the parent's nap times come to on screen.
    enum NapTimesState: Equatable, Sendable {
        /// The plan's values stand: every free time reads one.
        case plan
        /// No answer: free times read a dash, and freeing `free` is the way back.
        case noAnswer(free: Int)
        /// No plan to read: the times or the count do not fit the day.
        case noPlan
    }

    enum NapNote: Equatable, Sendable {
        case doesNotFit
        case usual(ClosedRange<Int>)
    }

    /// How far over the age's usual counts the parent's number can go: the
    /// stepper needs a top.
    static let napsOverUsual = 2

    var saved: Saved
    /// Changed times that do not fit yet: on screen only, so both can be
    /// changed when the first one alone does not fit.
    var held: [Time: Int] = [:]
    /// A change to the nap times, or to the count beside them, that has no
    /// answer yet: on screen only, the same as the held times.
    var heldNaps: NapTimes? = nil
    /// The age the plan uses, in months.
    var ageMonths: Int
    /// The baby's own figures while the plan is fitted: the preview and
    /// Auto's count follow them as the plan screen does.
    var fit: SleepFit? = nil

    var isHeld: Bool { !held.isEmpty || heldNaps != nil }

    /// `nil` past the table: night only, no naps and no fit check.
    var row: SleepUsualRow? { SleepUsualTable.row(month: ageMonths) }

    /// The schedule on screen: what would be read if the held times were saved.
    var shown: SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: held[.wake] ?? saved.wakeMinutes,
                              bedtimeMinutes: held[.bedtime] ?? saved.bedtimeMinutes,
                              napCountManual: heldNaps?.napCount ?? saved.napCount,
                              hintsOn: nil,
                              fixedNapTimes: heldNaps.map { Self.stored($0.fixed) } ?? saved.fixedNapTimes,
                              correctedAgeMonths: ageMonths)
    }

    static func stored(_ fixed: [Int?]) -> [Int]? {
        fixed.contains { $0 != nil } ? fixed.map { $0 ?? -1 } : nil
    }

    var misfit: SleepScheduleMisfit? { SleepScheduleFit.check(row: row, schedule: shown) }

    var plan: SleepBasePlan { SleepBasePlan.make(row: row, schedule: shown, fit: fit) }

    // MARK: Times

    /// Changes a time the way a picker does. A picker can also write back the
    /// time it already shows; that makes a default nobody changed the
    /// parent's own, so it is ignored.
    mutating func set(_ time: Time, to minutes: Int) {
        let before = shown
        let minutes = minutes.clamped(to: before.allowed(time))
        guard minutes != before[time] else { return }
        // Back at the time shown without it (stored, or the default, moved
        // or not) it is no change: holding it would make a default theirs.
        held[time] = nil
        if minutes != shown[time] { held[time] = minutes }
        settle()
    }

    /// The one-tap fix: the bedtime alone, at the time its button names. Not
    /// worked out again here: the age can have changed since it was drawn.
    /// The parent chose that time by its name, so unlike a picker put back
    /// (`set`) it is theirs even where it is the age's default.
    mutating func applyFix(bedtime: Int) {
        held[.bedtime] = bedtime
        settle()
    }

    /// Saves the held times together once they fit. Also for a new age, which
    /// can make them fit with no change by the parent.
    mutating func settle() {
        // Every time free has nothing to wait for. Held behind a wake that
        // does not fit, it would keep its count over a newer one.
        if let naps = heldNaps, Self.stored(naps.fixed) == nil {
            saved.napCount = naps.napCount
            saved.fixedNapTimes = nil
            heldNaps = nil
        }
        guard isHeld, misfit == nil, napTimesHaveAnswer else { return }
        for (time, minutes) in held { saved[time] = minutes }
        if let naps = heldNaps {
            saved.napCount = naps.napCount
            saved.fixedNapTimes = Self.stored(naps.fixed)
        }
        held = [:]
        heldNaps = nil
    }

    // MARK: Naps

    /// The number on screen: the parent's, or Auto's.
    var napCount: Int { shown.napCount ?? plan.napCount }

    /// A stored 0 at an age without "No naps" reads as Auto.
    var isAutoNaps: Bool { shown.napCount == nil }

    /// The numbers the parent can reach. A stored one outside them stays and
    /// moves only toward them.
    var napChoices: ClosedRange<Int>? {
        row.map { ($0.allowsNoNaps ? 0 : 1)...($0.naps.upperBound + Self.napsOverUsual) }
    }

    var canDecreaseNaps: Bool { napChoices.map { napCount > $0.lowerBound } ?? false }
    var canIncreaseNaps: Bool { napChoices.map { napCount < $0.upperBound } ?? false }

    /// From the number on screen, so the first tap moves Auto's own by one.
    mutating func decreaseNaps() {
        guard canDecreaseNaps else { return }
        setNapCount(napCount - 1)
    }

    mutating func increaseNaps() {
        guard canIncreaseNaps else { return }
        setNapCount(napCount + 1)
    }

    /// Not offered while a nap time is fixed: the times need the parent's count.
    mutating func backToAuto() {
        guard !shown.hasFixedTimes else { return }
        setNapCount(nil)
    }

    var canGoBackToAuto: Bool { !shown.hasFixedTimes }

    /// With no nap time fixed the count never waits for the wake and
    /// bedtime; "No naps" has no fit check, so it saves any held times with
    /// it. Beside fixed nap times it waits for their answer, which reads the
    /// wake and bedtime on screen: a lower count frees the removed naps'
    /// times, a higher one adds naps the plan fills.
    private mutating func setNapCount(_ count: Int?) {
        let fixed = shown.fixedNapTimes
        guard !fixed.isEmpty, let count, count > 0 else {
            saved.napCount = count
            if count == nil || count == 0 {
                saved.fixedNapTimes = nil
                heldNaps = nil
            }
            settle()
            return
        }
        let kept = (0..<2 * count).map { $0 < fixed.count ? fixed[$0] : nil }
        heldNaps = NapTimes(napCount: count, fixed: kept, changed: nil)
        settle()
    }

    /// About the parent's number, as the plan's hint is: Auto's is inside the
    /// usual counts, and when the times are wrong the fit check says so.
    var napNote: NapNote? {
        guard let row, let count = shown.napCount, count != 0 else { return nil }
        if !plan.napCountFits { return .doesNotFit }
        return row.naps.contains(count) ? nil : .usual(row.naps)
    }
}

// MARK: - Nap times

extension SleepScheduleEdit {
    /// The answer for the nap times on screen; nil with none fixed.
    var napTimesOutcome: SleepScheduleSolver.Outcome? {
        let shown = shown
        guard shown.hasFixedTimes else { return nil }
        return SleepScheduleSolver.outcome(row: row, wakeMinutes: shown.wakeMinutes,
                                           bedtimeMinutes: shown.bedtimeMinutes, fixed: shown.fixedNapTimes,
                                           changed: heldNaps?.changed)
    }

    private var napTimesHaveAnswer: Bool {
        guard let outcome = napTimesOutcome else { return true }
        if case .answer = outcome { return true }
        return false
    }

    var napTimesState: NapTimesState {
        if misfit != nil { return .noPlan }
        switch napTimesOutcome {
        case .answer?: return .plan
        case .free(let point)?: return .noAnswer(free: point)
        case .countDoesNotFit?: return .noPlan
        case nil: return plan.napCountFits ? .plan : .noPlan
        }
    }

    /// The nap edges the section lists, two per nap of the count in use.
    var napTimePoints: Int { row == nil ? 0 : 2 * napCount }

    /// The time the parent fixed at `point`, if any.
    func fixedNapTime(_ point: Int) -> Int? {
        let fixed = shown.fixedNapTimes
        return fixed.indices.contains(point) ? fixed[point] : nil
    }

    /// A free time's value: the plan in use, nil while it has none to read.
    func planNapTime(_ point: Int) -> Int? {
        guard napTimesState == .plan else { return nil }
        let naps = plan.naps
        guard naps.indices.contains(point / 2) else { return nil }
        return point % 2 == 0 ? naps[point / 2].start : naps[point / 2].end
    }

    /// What a fixed time's field offers: after the nearest fixed time before
    /// it, or wake, and before the nearest after it, or bedtime, on the grid.
    /// A start never passes its own end.
    func napTimeRange(_ point: Int) -> ClosedRange<Int> {
        let shown = shown, fixed = shown.fixedNapTimes, grid = SleepScheduleSolver.grid
        let before = fixed.indices.filter { $0 < point }.compactMap { fixed[$0] }.last ?? shown.wakeMinutes
        let after = fixed.indices.filter { $0 > point }.compactMap { fixed[$0] }.first ?? shown.bedtimeMinutes
        let low = (before / grid + 1) * grid, high = (after - 1) / grid * grid
        return low <= high ? low...high : low...low
    }

    /// Fixes a time; the first one makes the count in use the parent's.
    /// Held while it has no answer.
    mutating func fixNapTime(_ point: Int, at minutes: Int) {
        let count = napCount
        guard count > 0, (0..<2 * count).contains(point) else { return }
        let shown = shown
        var fixed = shown.fixedNapTimes.count == 2 * count ? shown.fixedNapTimes : Array(repeating: nil, count: 2 * count)
        let value = SleepScheduleSolver.nearestGrid(minutes).clamped(to: napTimeRange(point))
        guard fixed[point] != value else { return }
        fixed[point] = value
        heldNaps = NapTimes(napCount: count, fixed: fixed, changed: point)
        settle()
    }

    /// "Set": the value shown, on the grid.
    mutating func setNapTime(_ point: Int) {
        guard let value = planNapTime(point) else { return }
        fixNapTime(point, at: value)
    }

    mutating func clearNapTime(_ point: Int) {
        var fixed = shown.fixedNapTimes
        guard fixed.indices.contains(point), fixed[point] != nil else { return }
        fixed[point] = nil
        let changed = heldNaps?.changed.flatMap { fixed[$0] != nil ? $0 : nil }
        heldNaps = NapTimes(napCount: napCount, fixed: fixed, changed: changed)
        settle()
    }

    /// The count stays the parent's.
    mutating func clearAllNapTimes() {
        guard shown.hasFixedTimes else { return }
        heldNaps = NapTimes(napCount: napCount, fixed: Array(repeating: nil, count: 2 * napCount), changed: nil)
        settle()
    }

    /// The time the no-answer row names; saved once the rest has an answer.
    mutating func freeNamedNapTime() {
        guard case .noAnswer(let point) = napTimesState else { return }
        clearNapTime(point)
    }
}

extension SleepSchedule {
    subscript(time: SleepScheduleEdit.Time) -> Int {
        time == .wake ? wakeMinutes : bedtimeMinutes
    }

    /// What a picker for `time` offers, wherever the schedule is set. It
    /// always has the time it shows, or the picker would draw another.
    func choices(for time: SleepScheduleEdit.Time) -> ClosedRange<Int> {
        let shown = self[time]
        guard let allowed = allowed(time) else { return shown...shown }
        return min(allowed.lowerBound, shown)...max(allowed.upperBound, shown)
    }

    /// The times inside the limits. A default does not limit the other time:
    /// it moves out of the way (`resolve`). If it did, whether a pair could be
    /// picked would depend on which time was changed first.
    fileprivate func allowed(_ time: SleepScheduleEdit.Time) -> ClosedRange<Int>? {
        switch time {
        case .wake:
            return bedtimeIsSet
                ? SleepScheduleLimits.wakes(bedtimeMinutes: bedtimeMinutes) : SleepScheduleLimits.wake
        case .bedtime:
            return wakeIsSet
                ? SleepScheduleLimits.bedtimes(wakeMinutes: wakeMinutes)
                : SleepScheduleLimits.earliestBedtime...SleepScheduleLimits.latestBedtime
        }
    }
}

extension SleepScheduleEdit.Saved {
    /// With the 1.6 flag off the fixed times read as none here too, so a
    /// save writes none over them and they wait in the store.
    init(_ baby: Baby) {
        self.init(wakeMinutes: baby.sleepWakeMinutes, bedtimeMinutes: baby.sleepBedtimeMinutes,
                  napCount: baby.sleepNapCountManual,
                  fixedNapTimes: SleepSchedule.fixedTimesInForce(baby.sleepFixedNapTimes))
    }
}
