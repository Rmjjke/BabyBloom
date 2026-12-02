import XCTest
@testable import BabyBloom

/// The Live Activity's decisions, without ActivityKit. Every rule the app and
/// the Lock Screen must agree on lives in `LiveActivityPlanner`, so this file
/// is the contract: the ActivityKit glue only executes what it returns.
final class LiveActivityPlannerTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let open = LiveActivityGate(switchOn: true, systemEnabled: true, isPad: false)
    private let closedGates = [LiveActivityGate(switchOn: false, systemEnabled: true, isPad: false),
                               LiveActivityGate(switchOn: true, systemEnabled: false, isPad: false),
                               LiveActivityGate(switchOn: true, systemEnabled: true, isPad: true)]

    private func timer(_ kind: TimerKind, _ title: TimerTitle, minutesAgo: Double,
                       id: UUID = UUID()) -> RunningTimer {
        RunningTimer(entryID: id, kind: kind, title: title,
                     startTime: now.addingTimeInterval(-minutesAgo * 60))
    }

    private func activity(for t: RunningTimer, id: String = "A", title: TimerTitle? = nil,
                          startTime: Date? = nil, phase: ActivitySnapshot.Phase = .live,
                          showsSaved: Bool = false) -> ActivitySnapshot {
        ActivitySnapshot(activityID: id, entryID: t.entryID, kind: t.kind,
                         title: title ?? t.title, startTime: startTime ?? t.startTime,
                         phase: phase, showsSaved: showsSaved)
    }

    private func plan(running: [RunningTimer] = [], stopped: [UUID: StoppedTimer] = [:],
                      activities: [ActivitySnapshot] = [], alreadyStarted: Set<UUID> = [],
                      owed: Set<UUID> = [], gate: LiveActivityGate? = nil) -> [LiveActivityAction] {
        // Both steps, as a reconcile takes them.
        let owed = LiveActivityPlanner.owed(owed, running: running, activities: activities,
                                            started: alreadyStarted)
        return LiveActivityPlanner.plan(running: running, stopped: stopped, activities: activities,
                                        alreadyStarted: alreadyStarted, owed: owed,
                                        gate: gate ?? open, now: now)
    }

    func testStartsOneActivityPerKindForAFreshTimer() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 1)
        let nap = timer(.sleep, .nap, minutesAgo: 5)
        let actions = plan(running: [feed, nap])
        XCTAssertEqual(Set(actions.map(String.init(describing:))),
                       Set([LiveActivityAction.start(feed), .start(nap)].map(String.init(describing:))))
    }

    func testOnlyTheNewestRunningEntryPerKindGetsAnActivity() {
        let older = timer(.feeding, .breastLeft, minutesAgo: 30)
        let newer = timer(.feeding, .bottle, minutesAgo: 2)
        XCTAssertEqual(plan(running: [older, newer]), [.start(newer)])
        // An activity already shown for the older one gives way.
        XCTAssertEqual(plan(running: [older, newer], activities: [activity(for: older)]),
                       [.endImmediately(activityID: "A"), .start(newer)])
    }

    func testUpdatesTitleWhenSideChanges() {
        let feed = timer(.feeding, .breastRight, minutesAgo: 3)
        XCTAssertEqual(plan(running: [feed], activities: [activity(for: feed, title: .breastLeft)],
                            alreadyStarted: [feed.entryID]),
                       [.update(activityID: "A", title: .breastRight)])
        XCTAssertEqual(plan(running: [feed], activities: [activity(for: feed)],
                            alreadyStarted: [feed.entryID]), [])
    }

    /// "Saved" shows the store's title: a side changed just before the stop
    /// is in the final state even if the activity never got the update.
    func testStoppedEntryEndsSavedWithItsEndTimeAndStoreTitle() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 14)
        let endedAt = now.addingTimeInterval(-10)
        XCTAssertEqual(plan(stopped: [feed.entryID: StoppedTimer(endedAt: endedAt, title: .breastRight)],
                            activities: [activity(for: feed)]),
                       [.endSaved(activityID: "A", endedAt: endedAt, title: .breastRight)])
    }

    func testDeletedEntryEndsImmediately() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 14)
        XCTAssertEqual(plan(activities: [activity(for: feed)]), [.endImmediately(activityID: "A")])
    }

    /// A user who swiped the activity away must not see it come back on the
    /// next foreground: an entry gets one start.
    func testDoesNotRestartAnEntryAlreadyStarted() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 20)
        XCTAssertEqual(plan(running: [feed], alreadyStarted: [feed.entryID]), [])
    }

    /// After a re-arm the started set is empty, yet an activity still shown
    /// (or still being ended) must not get a twin.
    func testALiveActivityCoversItsEntryWithoutAStartRecord() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 20)
        XCTAssertEqual(plan(running: [feed], activities: [activity(for: feed)]), [])
    }

    func testNoStartAtOrAfterEightHours() {
        let atLimit = timer(.sleep, .night, minutesAgo: 8 * 60)
        XCTAssertEqual(plan(running: [atLimit]), [])
        let justUnder = RunningTimer(entryID: UUID(), kind: .sleep, title: .night,
                                     startTime: now.addingTimeInterval(-8 * 3600 + 1))
        XCTAssertEqual(plan(running: [justUnder]), [.start(justUnder)])
    }

    /// Past 8 h the app leaves a still-live activity alone, and still ends it
    /// "Saved" when the timer stops.
    func testAnActivityPastEightHoursIsKeptThenEndsSaved() {
        let night = timer(.sleep, .night, minutesAgo: 9 * 60)
        XCTAssertEqual(plan(running: [night], activities: [activity(for: night)],
                            alreadyStarted: [night.entryID]), [])
        let saved = StoppedTimer(endedAt: now, title: .night)
        XCTAssertEqual(plan(stopped: [night.entryID: saved], activities: [activity(for: night)]),
                       [.endSaved(activityID: "A", endedAt: now, title: .night)])
    }

    func testGateClosedEndsEverythingImmediatelyAndStartsNothing() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 5)
        let nap = timer(.sleep, .nap, minutesAgo: 5)
        let shown = [activity(for: feed, id: "F"), activity(for: nap, id: "S", phase: .ended)]
        for gate in closedGates {
            XCTAssertEqual(plan(running: [feed, nap], activities: shown, gate: gate),
                           [.endImmediately(activityID: "F"), .endImmediately(activityID: "S")],
                           "\(gate)")
            XCTAssertEqual(plan(running: [feed, nap], gate: gate), [], "\(gate)")
        }
    }

    /// iOS ends an activity at ~8 h but keeps it on the Lock Screen with its
    /// Stop button. When that timer stops, the card must not keep saying
    /// "the timer goes on".
    func testEndedByTheSystemGetsFinalContentOnceItsTimerStops() {
        let night = timer(.sleep, .night, minutesAgo: 9 * 60)
        let ended = activity(for: night, phase: .ended)
        XCTAssertEqual(plan(running: [night], activities: [ended], alreadyStarted: [night.entryID]), [],
                       "still running: left as iOS ended it")
        XCTAssertEqual(plan(stopped: [night.entryID: StoppedTimer(endedAt: now, title: .night)],
                            activities: [ended]),
                       [.endSaved(activityID: "A", endedAt: now, title: .night)])
        XCTAssertEqual(plan(activities: [ended]), [.endImmediately(activityID: "A")], "deleted")
        XCTAssertEqual(plan(stopped: [night.entryID: StoppedTimer(endedAt: now, title: .night)],
                            activities: [activity(for: night, phase: .ended, showsSaved: true)]),
                       [], "already shows Saved")
    }

    func testDismissedActivitiesAreIgnored() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 14)
        XCTAssertEqual(plan(stopped: [feed.entryID: StoppedTimer(endedAt: now, title: .breastLeft)],
                            activities: [activity(for: feed, phase: .gone)]), [])
        XCTAssertEqual(plan(activities: [activity(for: feed, phase: .gone)], gate: closedGates[0]), [])
    }

    /// Switching off (in the app or in iOS) and on again shows the
    /// running timer again; with the gate open, starts are kept per running entry.
    func testAClosedGateForgetsStartsSoReopeningRearms() {
        let feed = timer(.feeding, .breastLeft, minutesAgo: 20)
        let gone = UUID()
        for gate in closedGates {
            XCTAssertEqual(remembered([feed.entryID], running: [feed], gate: gate), [], "\(gate)")
        }
        XCTAssertEqual(remembered([feed.entryID, gone], running: [feed]), [feed.entryID])
        XCTAssertEqual(plan(running: [feed], alreadyStarted: []), [.start(feed)])
    }

    private func remembered(_ started: Set<UUID>, running: [RunningTimer],
                            activities: [ActivitySnapshot] = [], gate: LiveActivityGate? = nil,
                            startedBuild: String? = "1.4.0 (31)",
                            currentBuild: String = "1.4.0 (31)") -> Set<UUID> {
        LiveActivityPlanner.remembered(started, running: running, activities: activities,
                                       gate: gate ?? open, startedBuild: startedBuild,
                                       currentBuild: currentBuild)
    }

    /// An update ends the activity the way a swipe does: a start recorded
    /// under another build, or with no build (1.3.0 and earlier), earns the
    /// running timer one fresh start with its own start time.
    func testAnUpdateGivesARunningTimerOneFreshStart() {
        let nap = timer(.sleep, .nap, minutesAgo: 3)
        for startedBuild in [nil, "1.3.0 (30)", "1.4.0 (30)"] as [String?] {
            let started = remembered([nap.entryID], running: [nap], startedBuild: startedBuild)
            XCTAssertEqual(started, [], "\(String(describing: startedBuild))")
            let actions = plan(running: [nap], alreadyStarted: started)
            XCTAssertEqual(actions, [.start(nap)], "\(String(describing: startedBuild))")
            if case .start(let t) = actions.first {
                XCTAssertEqual(t.startTime, nap.startTime)
            }
        }
    }

    /// Inside one build an activity the user swiped away stays away.
    func testInsideOneBuildASwipedActivityStaysAway() {
        let nap = timer(.sleep, .nap, minutesAgo: 3)
        let swiped = activity(for: nap, phase: .gone)
        let started = remembered([nap.entryID], running: [nap], activities: [swiped])
        XCTAssertEqual(started, [nap.entryID])
        XCTAssertEqual(plan(running: [nap], activities: [swiped], alreadyStarted: started), [])
        XCTAssertEqual(plan(running: [nap], alreadyStarted: remembered([nap.entryID], running: [nap])), [])
    }

    /// An activity that survived the update is not started twice, and stays
    /// remembered, so a swipe after the update keeps it away.
    func testAnActivityThatSurvivedTheUpdateIsNotStartedTwice() {
        let feed = timer(.feeding, .breastRight, minutesAgo: 10)
        let live = activity(for: feed)
        let started = remembered([feed.entryID], running: [feed], activities: [live], startedBuild: nil)
        XCTAssertEqual(started, [feed.entryID])
        XCTAssertEqual(plan(running: [feed], activities: [live], alreadyStarted: started), [])
        XCTAssertEqual(plan(running: [feed], activities: [activity(for: feed, phase: .gone)],
                            alreadyStarted: started), [])
    }

    /// An update that leaves the old build's activity ended but on the Lock
    /// Screen: the fresh start replaces it, so the timer has one card.
    func testAnEndedCardLeftByTheUpdateIsReplacedNotDoubled() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let ended = activity(for: nap, id: "old", phase: .ended)
        let started = remembered([nap.entryID], running: [nap], activities: [ended], startedBuild: "1.3.0 (30)")
        XCTAssertEqual(started, [])
        XCTAssertEqual(plan(running: [nap], activities: [ended], alreadyStarted: started),
                       [.endImmediately(activityID: "old"), .start(nap)])
    }

    // MARK: A timer continued after its stop

    /// The stop forgot the start, so the "Saved" card gives way to a new
    /// activity that counts from the sleep's own start.
    func testAContinuedTimerReplacesItsSavedCard() {
        let nap = timer(.sleep, .nap, minutesAgo: 40)
        let saved = activity(for: nap, phase: .ended, showsSaved: true)
        let started = remembered([nap.entryID], running: [], activities: [saved], startedBuild: "1.5.0 (40)")
        XCTAssertEqual(started, [], "the stop's reconcile")
        XCTAssertEqual(plan(running: [nap], activities: [saved], alreadyStarted: started),
                       [.endImmediately(activityID: "A"), .start(nap)])
        XCTAssertEqual(plan(running: [nap], alreadyStarted: started), [.start(nap)],
                       "swiped away before the stop, or off the screen since")
        XCTAssertEqual(plan(running: [nap], activities: [activity(for: nap, phase: .gone)], alreadyStarted: started),
                       [.start(nap)], "iOS can still report one that has gone")
    }

    func testAContinuedTimerPastEightHoursLosesItsSavedCardAndGetsNoNewOne() {
        let nap = timer(.sleep, .nap, minutesAgo: 8 * 60)
        XCTAssertEqual(plan(running: [nap], activities: [activity(for: nap, phase: .ended, showsSaved: true)]),
                       [.endImmediately(activityID: "A")])
    }

    /// iOS can still report the stopped activity as live.
    func testATimerContinuedRightAfterItsStopStillGetsANewActivity() {
        let nap = timer(.sleep, .nap, minutesAgo: 40)
        let other = timer(.feeding, .bottle, minutesAgo: 5)
        let reported = [activity(for: nap), activity(for: other, id: "F")]
        XCTAssertEqual(plan(running: [nap, other], activities: reported), [], "read as reported, it covers its timer")

        let running: Set<UUID> = [nap.entryID, other.entryID]
        let read = LiveActivityPlanner.withSentEnds(reported, running: running, saved: ["A"])
        XCTAssertEqual(read, [activity(for: nap, phase: .ended, showsSaved: true), activity(for: other, id: "F")])
        XCTAssertEqual(plan(running: [nap, other], activities: read),
                       [.endImmediately(activityID: "A"), .start(nap)])
        let shown = [activity(for: nap, showsSaved: true)]
        XCTAssertEqual(LiveActivityPlanner.withSentEnds(shown, running: running, saved: []),
                       [activity(for: nap, phase: .ended, showsSaved: true)], "the app was relaunched since")
        XCTAssertEqual(LiveActivityPlanner.withSentEnds(reported, running: [other.entryID], saved: ["A"]), reported,
                       "not continued: its end can be sent again")
        let gone = [activity(for: nap, phase: .gone)]
        XCTAssertEqual(LiveActivityPlanner.withSentEnds(gone, running: running, saved: ["A"]), gone)
    }

    // MARK: A changed start

    /// An activity's start is fixed, so a new one takes over, though the
    /// entry has used up its start.
    func testAChangedStartReplacesTheActivity() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        for old in [nap.startTime.addingTimeInterval(600), nap.startTime.addingTimeInterval(-600)] {
            XCTAssertEqual(plan(running: [nap], activities: [activity(for: nap, startTime: old)],
                                alreadyStarted: [nap.entryID]),
                           [.endImmediately(activityID: "A"), .start(nap)])
        }
    }

    func testARoundedStartIsTheSameStart() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let rounded = activity(for: nap, startTime: nap.startTime.addingTimeInterval(0.9))
        XCTAssertEqual(plan(running: [nap], activities: [rounded], alreadyStarted: [nap.entryID]), [])
    }

    /// A type change alone keeps the activity.
    func testAChangedTypeUpdatesTheActivityInPlace() {
        let night = timer(.sleep, .night, minutesAgo: 30)
        XCTAssertEqual(plan(running: [night], activities: [activity(for: night, title: .nap)],
                            alreadyStarted: [night.entryID]),
                       [.update(activityID: "A", title: .night)])
    }

    /// Its end is asynchronous: the next reconcile can still see it as live.
    func testTheReplacedActivityBesideTheNewOneStartsNoThird() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let old = activity(for: nap, id: "old", startTime: nap.startTime.addingTimeInterval(600))
        XCTAssertEqual(plan(running: [nap], activities: [old, activity(for: nap, id: "new")],
                            alreadyStarted: [nap.entryID]),
                       [.endImmediately(activityID: "old")])
    }

    func testASwipedAwayActivityStaysAwayAfterAChangedStart() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let gone = activity(for: nap, startTime: nap.startTime.addingTimeInterval(600), phase: .gone)
        XCTAssertEqual(plan(running: [nap], activities: [gone], alreadyStarted: [nap.entryID]), [])
    }

    func testAStartMovedEightHoursBackEndsTheActivity() {
        let night = timer(.sleep, .night, minutesAgo: 8 * 60)
        let old = night.startTime.addingTimeInterval(3600)
        XCTAssertEqual(plan(running: [night], activities: [activity(for: night, startTime: old)],
                            alreadyStarted: [night.entryID]),
                       [.endImmediately(activityID: "A")])
    }

    /// Ended by iOS at its eight hours; the start then moved to a later time.
    func testAnEndedCardIsReplacedOnceItsStartHasMoved() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let ended = activity(for: nap, startTime: nap.startTime.addingTimeInterval(-8 * 3600), phase: .ended)
        XCTAssertEqual(plan(running: [nap], activities: [ended], alreadyStarted: [nap.entryID]),
                       [.endImmediately(activityID: "A"), .start(nap)])
    }

    /// Moved 8 h back by mistake, the timer loses its activity; corrected, it
    /// gets one again, with the old one dismissed or no longer listed.
    func testAStartMovedEightHoursBackAndCorrectedGetsAnActivity() {
        let mistaken = timer(.sleep, .night, minutesAgo: 9 * 60)
        let id = mistaken.entryID
        let old = activity(for: mistaken, startTime: now.addingTimeInterval(-1800))
        var owed = LiveActivityPlanner.owed([], running: [mistaken], activities: [old], started: [id])
        XCTAssertEqual(owed, [id])
        owed = LiveActivityPlanner.owed(owed, running: [mistaken], activities: [], started: [id])
        XCTAssertEqual(owed, [id])
        XCTAssertEqual(plan(running: [mistaken], alreadyStarted: [id], owed: owed), [])

        let corrected = timer(.sleep, .night, minutesAgo: 30, id: id)
        for left in [[], [activity(for: corrected, phase: .gone)]] {
            XCTAssertEqual(plan(running: [corrected], activities: left, alreadyStarted: [id], owed: owed),
                           [.start(corrected)])
        }
    }

    /// The request failed: by the next reconcile the old activity is gone.
    func testAFailedReplacementIsTriedAgain() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        XCTAssertEqual(plan(running: [nap], alreadyStarted: [nap.entryID], owed: [nap.entryID]), [.start(nap)])
    }

    func testNothingIsOwedOnceTheRightActivityIsLive() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let old = activity(for: nap, id: "old", startTime: nap.startTime.addingTimeInterval(600))
        let new = activity(for: nap, id: "new")
        for activities in [[new], [old, new]] {
            XCTAssertEqual(LiveActivityPlanner.owed([nap.entryID], running: [nap], activities: activities,
                                                    started: [nap.entryID]), [])
        }
        // The new one is then swiped away.
        XCTAssertEqual(plan(running: [nap], activities: [activity(for: nap, phase: .gone)],
                            alreadyStarted: [nap.entryID]), [])
    }

    func testOnlyATimerThatUsedItsStartIsOwedOne() {
        let nap = timer(.sleep, .nap, minutesAgo: 30)
        let moved = nap.startTime.addingTimeInterval(600)
        XCTAssertEqual(LiveActivityPlanner.owed([], running: [nap],
                                                activities: [activity(for: nap, startTime: moved, phase: .gone)],
                                                started: [nap.entryID]), [], "swiped away")
        // A closed gate and a stopped timer both leave no start behind.
        XCTAssertEqual(LiveActivityPlanner.owed([nap.entryID], running: [nap],
                                                activities: [activity(for: nap, startTime: moved)],
                                                started: []), [])
    }

    func testTitleMapping() {
        func feed(_ type: FeedingEntry.FeedingType, _ side: FeedingEntry.BreastSide?) -> FeedingEntry {
            FeedingEntry(startTime: now, type: type, side: side, volumeML: nil)
        }
        XCTAssertEqual(TimerTitle.of(feed(.breast, nil)), .breast)
        XCTAssertEqual(TimerTitle.of(feed(.breast, .left)), .breastLeft)
        XCTAssertEqual(TimerTitle.of(feed(.breast, .right)), .breastRight)
        XCTAssertEqual(TimerTitle.of(feed(.breast, .both)), .breastBoth)
        XCTAssertEqual(TimerTitle.of(feed(.formula, nil)), .bottle)
        XCTAssertEqual(TimerTitle.of(feed(.pumped, .left)), .bottle)
        XCTAssertEqual(TimerTitle.of(SleepEntry(startTime: now, type: .nap)), .nap)
        XCTAssertEqual(TimerTitle.of(SleepEntry(startTime: now, type: .night)), .night)
        XCTAssertEqual(TimerTitle.breastLeft.key, "live_activity.title.bf_left")
        XCTAssertEqual(TimerTitle.bottle.key, "live_activity.title.bottle")
    }
}
