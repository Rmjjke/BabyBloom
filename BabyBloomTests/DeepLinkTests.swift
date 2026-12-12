import XCTest
@testable import BabyBloom

/// Test runs open these exact URLs, so the round trip and the rejects are pinned.
final class DeepLinkTests: XCTestCase {

    func testEveryDestinationRoundTrips() {
        for destination in DeepLink.Destination.allCases {
            XCTAssertEqual(DeepLink.destination(from: DeepLink.url(destination)), destination)
        }
        XCTAssertEqual(DeepLink.url(.feeding).absoluteString, "nenita://tab/feeding")
    }

    func testCaseInsensitive() {
        XCTAssertEqual(DeepLink.destination(from: URL(string: "NENITA://Tab/Sleep")!), .sleep)
    }

    func testRejectsAnythingElse() {
        for string in ["nenita://tab/", "nenita://tab/more", "nenita://tab/feeding/extra",
                       "nenita://growth/feeding", "https://tab/feeding", "nenita:feeding"] {
            XCTAssertNil(DeepLink.destination(from: URL(string: string)!), string)
        }
    }

    /// The widget's capsule starts a feed only when none runs and a Baby
    /// exists, and the per-minute copies of the entry keep that state.
    func testWidgetControlFollowsTheRunningFeed() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let idle = BabyBloomEntry(date: now, babyName: "Mia", lastFeedingTime: nil,
                                  sleepStartTime: nil, lastSleepDuration: nil,
                                  todayFeedingCount: 0, isAsleep: false, nextFeedingTime: nil)
        XCTAssertEqual(WidgetControl.state(for: idle), .start)
        let start = now.addingTimeInterval(-600)
        let running = BabyBloomEntry(date: now, babyName: "Mia", lastFeedingTime: start,
                                     sleepStartTime: nil, lastSleepDuration: nil,
                                     todayFeedingCount: 1, isAsleep: false, nextFeedingTime: nil,
                                     runningFeedStart: start, runningFeedTitle: .bottle)
        let nextMinute = running.at(now.addingTimeInterval(60))
        XCTAssertEqual(WidgetControl.state(for: nextMinute), .running(since: start))
        XCTAssertEqual(nextMinute.runningFeedTitle, .bottle, "at() must copy the title")

        let beforeOnboarding = BabyBloomEntry(date: now, babyName: "Baby", lastFeedingTime: nil,
                                              sleepStartTime: nil, lastSleepDuration: nil,
                                              todayFeedingCount: 0, isAsleep: false,
                                              nextFeedingTime: nil, hasBaby: false)
        XCTAssertEqual(WidgetControl.state(for: beforeOnboarding.at(now)), .openApp)
    }

    /// `at(_:)` rebuilds the entry field by field, so a field it forgets
    /// freezes at its default in every entry after the first. The fixture sets
    /// every field away from its plain value (checked below), so a new field
    /// left out of either fails here by name.
    func testAtCopiesEveryField() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let full = BabyBloomEntry(date: now, babyName: "Mia", lastFeedingTime: now.addingTimeInterval(-600),
                                  sleepStartTime: now.addingTimeInterval(-3000), lastSleepDuration: "1 h",
                                  todayFeedingCount: 3, isAsleep: true, nextFeedingTime: now.addingTimeInterval(900),
                                  runningFeedStart: now.addingTimeInterval(-60), runningFeedTitle: .bottle,
                                  hasBaby: false, pinnedNow: now.addingTimeInterval(-100), pinTicks: true,
                                  runningSleepID: UUID(), runningSleepStart: now.addingTimeInterval(-3000),
                                  lastSleepEnd: now.addingTimeInterval(-5000), hasLoggedASleep: true,
                                  refusal: .overlap, refusalUntil: now.addingTimeInterval(100), rhythmOn: true,
                                  girl: true)
        let plain = BabyBloomEntry(date: now, babyName: "", lastFeedingTime: nil, sleepStartTime: nil,
                                   lastSleepDuration: nil, todayFeedingCount: 0, isAsleep: false, nextFeedingTime: nil)
        let later = full.at(now.addingTimeInterval(60))

        func fields(_ entry: BabyBloomEntry) -> [String: String] {
            Dictionary(uniqueKeysWithValues: Mirror(reflecting: entry).children.compactMap { child in
                child.label.map { ($0, String(describing: child.value)) }
            })
        }
        let original = fields(full), copied = fields(later), bare = fields(plain)
        XCTAssertEqual(Set(original.keys), Set(copied.keys))
        for (name, value) in original where name != "date" {
            XCTAssertNotEqual(value, bare[name], "the fixture leaves \(name) at its plain value")
            // A ticking pin moves with the entry; it is checked on its own.
            guard name != "pinnedNow" else { continue }
            XCTAssertEqual(copied[name], value, "at() does not copy \(name)")
        }
        XCTAssertEqual(later.pinnedNow, now.addingTimeInterval(-40))
    }

    func testEveryDestinationHasATab() {
        for destination in DeepLink.Destination.allCases {
            XCTAssertEqual(MainTabView.Tab(destination).rawValue,
                           destination == .home ? "dashboard" : destination.rawValue)
        }
    }
}
