import Foundation

/// A sleep stopped from its Live Activity, as that stop saved it. The Lock
/// Screen has nowhere to ask, so the app asks when it is next opened.
struct SleepStopToCheck: Codable, Equatable, Sendable {
    /// Later than this the stop is not asked about.
    static let limit: TimeInterval = 2 * 3600

    let id: UUID
    let start: Date
    let end: Date
    let type: SleepEntry.SleepType

    /// nil while the sleep runs.
    init?(_ piece: SleepPiece) {
        guard let end = piece.end else { return nil }
        id = piece.id
        start = piece.start
        self.end = end
        type = piece.type
    }

    /// A stop ahead of the clock means the clock was set back: how long ago
    /// it was is not known.
    func isRecent(now: Date) -> Bool {
        end <= now && now.timeIntervalSince(end) <= Self.limit
    }

    /// The record is as the stop left it: not changed, continued or deleted.
    func isUnchanged(_ piece: SleepPiece?) -> Bool {
        piece.flatMap(SleepStopToCheck.init) == self
    }
}

/// A sleep started from the widget, as that start saved it. The widget has
/// nowhere to ask the start's questions, so the app asks when it is next
/// opened, while the sleep still runs as it began.
struct SleepStartToCheck: Codable, Equatable, Sendable {
    /// Later than this the start is not asked about.
    static let limit = SleepStopToCheck.limit

    let id: UUID
    let start: Date
    let type: SleepEntry.SleepType

    /// nil once the sleep has stopped.
    init?(_ piece: SleepPiece) {
        guard piece.isRunning else { return nil }
        id = piece.id
        start = piece.start
        type = piece.type
    }

    /// A start ahead of the clock means the clock was set back.
    func isRecent(now: Date) -> Bool {
        start <= now && now.timeIntervalSince(start) <= Self.limit
    }

    /// Still running, with the start and type it began with.
    func isUnchanged(_ piece: SleepPiece?) -> Bool {
        piece.flatMap(SleepStartToCheck.init) == self
    }
}

/// What the timer leaves for later on the phone it ran on.
extension SleepPlanDeviceSettings {
    /// The sleep "Continue Timer" brought back last. It was counted at its
    /// first stop, so its later stops are not. Nor is a Live Activity started
    /// for it: most had one before, and whether this one did is not kept.
    var continuedSleepID: UUID? {
        defaults.string(forKey: Self.continuedSleepKey).flatMap { UUID(uuidString: $0) }
    }

    /// Kept after the stop; the next continued sleep replaces it.
    func setContinuedSleep(_ id: UUID) {
        defaults.set(id.uuidString, forKey: Self.continuedSleepKey)
    }

    /// Whether a stop of this sleep is a new record to count.
    func countsStop(of id: UUID) -> Bool { continuedSleepID != id }

    /// The last stop from a Live Activity, until it is asked about or dropped.
    var stopToCheck: SleepStopToCheck? {
        guard let data = defaults.data(forKey: Self.stopToCheckKey) else { return nil }
        return try? JSONDecoder().decode(SleepStopToCheck.self, from: data)
    }

    func setStopToCheck(_ stop: SleepStopToCheck?) {
        defaults.set(stop.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.stopToCheckKey)
    }

    /// The last start from the widget, until it is asked about or dropped.
    var startToCheck: SleepStartToCheck? {
        guard let data = defaults.data(forKey: Self.startToCheckKey) else { return nil }
        return try? JSONDecoder().decode(SleepStartToCheck.self, from: data)
    }

    func setStartToCheck(_ start: SleepStartToCheck?) {
        defaults.set(start.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.startToCheckKey)
    }

    private static var continuedSleepKey: String { keyPrefix + "timer.continued" }
    private static var stopToCheckKey: String { keyPrefix + "timer.stopToCheck" }
    private static var startToCheckKey: String { keyPrefix + "timer.startToCheck" }
}
