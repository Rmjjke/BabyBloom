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
        var over: Saved?

        func times(over saved: Saved) -> [Time: Int] { saved == over ? times : [:] }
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
    /// The age the plan uses, in months.
    var ageMonths: Int
    /// The baby's own figures while the plan is fitted: the preview and
    /// Auto's count follow them as the plan screen does.
    var fit: SleepFit? = nil

    var isHeld: Bool { !held.isEmpty }

    /// `nil` past the table: night only, no naps and no fit check.
    var row: SleepUsualRow? { SleepUsualTable.row(month: ageMonths) }

    /// The schedule on screen: what would be read if the held times were saved.
    var shown: SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: held[.wake] ?? saved.wakeMinutes,
                              bedtimeMinutes: held[.bedtime] ?? saved.bedtimeMinutes,
                              napCountManual: saved.napCount,
                              hintsOn: nil,
                              correctedAgeMonths: ageMonths)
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
        guard isHeld, misfit == nil else { return }
        for (time, minutes) in held { saved[time] = minutes }
        held = [:]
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

    mutating func backToAuto() {
        setNapCount(nil)
    }

    /// The count never waits for the times; "No naps" has no fit check, so it
    /// saves any held times with it.
    private mutating func setNapCount(_ count: Int?) {
        saved.napCount = count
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
    init(_ baby: Baby) {
        self.init(wakeMinutes: baby.sleepWakeMinutes, bedtimeMinutes: baby.sleepBedtimeMinutes,
                  napCount: baby.sleepNapCountManual)
    }
}
