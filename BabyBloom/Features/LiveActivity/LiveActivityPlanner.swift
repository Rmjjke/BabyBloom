import Foundation

/// A timer the store says is running, reduced to what the activity needs.
struct RunningTimer: Equatable, Sendable {
    let entryID: UUID
    let kind: TimerKind
    let title: TimerTitle
    let startTime: Date
}

/// A timer the store says has stopped: what its final "Saved" state shows.
struct StoppedTimer: Equatable, Sendable {
    let endedAt: Date
    let title: TimerTitle
}

/// An activity as ActivityKit reports it.
struct ActivitySnapshot: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// `.active` or `.stale` (and any state newer than this code).
        case live
        /// Ended — by the app, or by iOS at ~8 h — yet possibly still on the
        /// Lock Screen for up to four more hours.
        case ended
        /// Dismissed: off the screen, nothing left to correct.
        case gone
    }

    let activityID: String
    let entryID: UUID
    let kind: TimerKind
    let title: TimerTitle
    /// What its timer counts from, fixed when it was requested.
    let startTime: Date
    let phase: Phase
    /// The content already shows "Saved" (`endedAt` set): nothing to add.
    let showsSaved: Bool
}

struct LiveActivityGate: Equatable, Sendable {
    var switchOn: Bool
    var systemEnabled: Bool
    var isPad: Bool

    var isOpen: Bool { switchOn && systemEnabled && !isPad }
}

enum LiveActivityAction: Equatable, Sendable {
    case start(RunningTimer)
    case update(activityID: String, title: TimerTitle)
    case endSaved(activityID: String, endedAt: Date, title: TimerTitle)
    case endImmediately(activityID: String)
}

/// Every rule the app and the Lock Screen must agree on, as a pure function —
/// `LiveActivitySync` only executes what this returns. Being idempotent is the
/// point: any caller may reconcile at any time, and a missed call site is
/// repaired by the next one instead of leaving a lie on the Lock Screen.
enum LiveActivityPlanner {

    /// The system ends an activity after about eight hours; starting one for an
    /// older timer would only show the "continues in the app" state at once.
    static let maxAge: TimeInterval = 8 * 3600

    /// Less than this between an activity's start and its timer's is the
    /// same start: a rounded copy must not restart it on every reconcile.
    static let startTolerance: TimeInterval = 1

    /// Which entries have used up their one start. A closed gate ends every
    /// activity, so it also forgets them all: the switch or iOS turning Live
    /// Activities back on shows the running timer again, while an
    /// activity the user swiped away stays away.
    ///
    /// An app update ends the activities too, and the app cannot tell that
    /// from a swipe: starts recorded under another build (or with no build
    /// recorded, as before this rule) are forgotten, except for entries whose
    /// activity is still live, so a running timer earns one fresh start per
    /// update and the swipe rule holds inside one build.
    static func remembered(_ started: Set<UUID>, running: [RunningTimer],
                           activities: [ActivitySnapshot], gate: LiveActivityGate,
                           startedBuild: String?, currentBuild: String) -> Set<UUID> {
        guard gate.isOpen else { return [] }
        let kept = startedBuild == currentBuild
            ? started
            : started.intersection(activities.filter { $0.phase == .live }.map(\.entryID))
        return kept.intersection(running.map(\.entryID))
    }

    /// The timers owed another activity by a changed start. The old one ends
    /// at once, but a request for the new one can fail or have to wait (a
    /// start moved 8 h back by mistake, then corrected), so a timer stays owed
    /// until an activity with its start is live. A swiped-away activity earns
    /// nothing. Only a timer that has used its one start can be owed, so a
    /// closed gate, which forgets the starts, clears these too.
    static func owed(_ owed: Set<UUID>, running: [RunningTimer],
                     activities: [ActivitySnapshot], started: Set<UUID>) -> Set<UUID> {
        var owed = owed
        for timer in shown(running).values {
            let own = activities.filter { $0.entryID == timer.entryID }
            if isCovered(timer, by: own) {
                owed.remove(timer.entryID)
            } else if own.contains(where: { $0.phase != .gone && hasMoved($0, from: timer) }) {
                owed.insert(timer.entryID)
            }
        }
        return owed.intersection(started)
    }

    /// Reads a running timer's activity as ended already when it was sent its
    /// "Saved" end or shows it: iOS can report it as live for a moment after.
    /// A timer continued in that moment would count it as its own and get no
    /// new one. Every other activity stays as reported, so an end that did
    /// not take is still sent again. Only "Continue Timer" makes a stopped
    /// timer run again, and it is behind the day-plan flag.
    /// - Parameters:
    ///   - running: the entries whose timers run.
    ///   - saved: the ids of the activities sent that end.
    static func withSentEnds(_ activities: [ActivitySnapshot], running: Set<UUID>,
                             saved: Set<String>) -> [ActivitySnapshot] {
        activities.map { activity in
            guard activity.phase == .live, running.contains(activity.entryID),
                  activity.showsSaved || saved.contains(activity.activityID) else { return activity }
            return ActivitySnapshot(activityID: activity.activityID, entryID: activity.entryID, kind: activity.kind,
                                    title: activity.title, startTime: activity.startTime,
                                    phase: .ended, showsSaved: true)
        }
    }

    static func plan(running: [RunningTimer],
                     stopped: [UUID: StoppedTimer],
                     activities: [ActivitySnapshot],
                     alreadyStarted: Set<UUID>,
                     owed: Set<UUID>,
                     gate: LiveActivityGate,
                     now: Date) -> [LiveActivityAction] {
        guard gate.isOpen else {
            return activities.filter { $0.phase != .gone }
                .map { .endImmediately(activityID: $0.activityID) }
        }

        let shown = shown(running)
        let runningIDs = Set(running.map(\.entryID))

        var actions: [LiveActivityAction] = []
        for activity in activities {
            switch activity.phase {
            case .gone:
                continue
            case .live:
                if let timer = shown[activity.kind], timer.entryID == activity.entryID {
                    if hasMoved(activity, from: timer) {
                        // Its start cannot be changed: a new one takes over.
                        actions.append(.endImmediately(activityID: activity.activityID))
                    } else if timer.title != activity.title {
                        actions.append(.update(activityID: activity.activityID, title: timer.title))
                    }
                } else {
                    // Stopped, deleted, or still running but no longer the one shown.
                    actions.append(finish(activity, stopped: stopped))
                }
            case .ended:
                // iOS ends a timer's activity at ~8 h but leaves it on the Lock
                // Screen, Stop button and all. Once that timer stops, the stale
                // card gets the same final content as any other.
                if !activity.showsSaved, !runningIDs.contains(activity.entryID) {
                    actions.append(finish(activity, stopped: stopped))
                } else if activity.showsSaved, runningIDs.contains(activity.entryID) {
                    // Continued after its stop: "Saved" is no longer true,
                    // whether or not the timer gets a new activity.
                    actions.append(.endImmediately(activityID: activity.activityID))
                } else if let timer = shown[activity.kind], timer.entryID == activity.entryID,
                          hasMoved(activity, from: timer) {
                    actions.append(.endImmediately(activityID: activity.activityID))
                }
            }
        }

        for kind in [TimerKind.feeding, .sleep] {
            guard let timer = shown[kind] else { continue }
            let own = activities.filter { $0.entryID == timer.entryID }
            guard !isCovered(timer, by: own),
                  owed.contains(timer.entryID) || !alreadyStarted.contains(timer.entryID),
                  now.timeIntervalSince(timer.startTime) < maxAge else { continue }
            // An update may leave the old build's ended card on the Lock
            // Screen: the fresh start replaces it instead of standing beside it.
            for stale in own where stale.phase == .ended && !stale.showsSaved && !hasMoved(stale, from: timer) {
                actions.append(.endImmediately(activityID: stale.activityID))
            }
            actions.append(.start(timer))
        }
        return actions
    }

    /// The app shows the newest running entry per kind (startTime-descending
    /// queries, `first(where: isActive)`); the activity mirrors that one.
    private static func shown(_ running: [RunningTimer]) -> [TimerKind: RunningTimer] {
        var shown: [TimerKind: RunningTimer] = [:]
        for timer in running where (shown[timer.kind]?.startTime ?? .distantPast) < timer.startTime {
            shown[timer.kind] = timer
        }
        return shown
    }

    /// One with its start is live. The one it replaced may still read as live
    /// beside it for a moment.
    private static func isCovered(_ timer: RunningTimer, by own: [ActivitySnapshot]) -> Bool {
        own.contains { $0.phase == .live && !hasMoved($0, from: timer) }
    }

    private static func hasMoved(_ activity: ActivitySnapshot, from timer: RunningTimer) -> Bool {
        !activity.showsSaved && abs(activity.startTime.timeIntervalSince(timer.startTime)) >= startTolerance
    }

    private static func finish(_ activity: ActivitySnapshot,
                               stopped: [UUID: StoppedTimer]) -> LiveActivityAction {
        if let entry = stopped[activity.entryID] {
            return .endSaved(activityID: activity.activityID, endedAt: entry.endedAt, title: entry.title)
        }
        return .endImmediately(activityID: activity.activityID)
    }
}
