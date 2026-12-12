import SwiftData
import XCTest
@testable import BabyBloom

/// The free plan is 1.5.0's: on every day-plan seed, at nine moments of one
/// day, the plan's times and the reminder chain equal the lines recorded from
/// the v1.5.0+33 tree (`FreePlan150Fixture`). Every day-plan seed of 1.5.0 but
/// `remindersFull`, which switches on the host's own reminders (its pieces are
/// `dayOnPlan`'s). A line changes only with a named engine fix. Seeds added
/// after 1.5.0 have no 1.5.0 plan and are not compared.
///
/// To record again from a tree, add this file and a `FreePlan150Fixture` with
/// no lines, run `testPrintTheLines`, and copy the `FREEPLAN|` lines of the log
/// (on a tree before the plan's modes, drop the two `mode: .table` arguments).
@MainActor
final class FreePlan150Tests: XCTestCase {

    func testTheFreePlanIsTheOneOf150() throws {
        let recorded = Dictionary(FreePlan150Fixture.lines.map { (Self.key(of: $0), $0) }) { first, _ in first }
        XCTAssertEqual(recorded.count, FreePlan150Fixture.lines.count, "a seed and moment recorded twice")
        let seeds = Set(recorded.keys.map { String($0.split(separator: " ")[0]) })
        let now = try FreePlanSnapshot.lines().filter { seeds.contains(String($0.split(separator: " ")[0])) }
        XCTAssertEqual(Set(now.map(Self.key(of:))), Set(recorded.keys), "a 1.5.0 seed or moment is gone")
        for line in now {
            XCTAssertEqual(line, recorded[Self.key(of: line)], "1.5.0 and now differ")
        }
    }

    /// Prints the lines for a new fixture; asserts nothing.
    func testPrintTheLines() throws {
        guard FreePlan150Fixture.lines.isEmpty else { return }
        for line in try FreePlanSnapshot.lines() { print("FREEPLAN|\(line)") }
    }

    /// "<seed> <moment>", the line's first two words.
    private static func key(of line: String) -> String {
        line.split(separator: " ", maxSplits: 2).prefix(2).joined(separator: " ")
    }
}

/// One line per seed and moment: the free plan and its reminder chain, in
/// minutes from the day's midnight, so the line does not depend on the zone.
/// It uses only what 1.5.0 and 1.6 both have.
@MainActor
enum FreePlanSnapshot {
    static let day = "2026-11-30"
    static let moments = ["03:00", "06:30", "09:00", "11:00", "13:30", "16:00", "18:30", "21:00", "23:30"]

    /// `remindersFull` is left out: its seed switches on this host's own
    /// reminders; its pieces are `dayOnPlan`'s.
    static var scenarios: [SeedScenario] {
        SeedScenario.dayPlanScenarios.filter { $0 != .remindersFull }.sorted { $0.rawValue < $1.rawValue }
    }

    static func lines() throws -> [String] {
        var lines: [String] = []
        for scenario in scenarios {
            for moment in moments { lines.append(try line(scenario, at: moment)) }
        }
        return lines
    }

    static func line(_ scenario: SeedScenario, at moment: String) throws -> String {
        let now = try XCTUnwrap(AppClock.parse("\(day)T\(moment):00"))
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: now)
        func minutes(_ date: Date) -> Int { Int(date.timeIntervalSince(midnight) / 60) }

        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        let context = container.mainContext
        // The age seeds keep finished pieces only since 1.6; 1.5.0 left a sleep running.
        scenario.seedDayPlan(into: context, now: now, leavesRunning: true)
        // Every plan reminder on, in a suite of its own: the chain at its fullest.
        let suiteName = "FreePlanSnapshot.\(UUID().uuidString)"
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { suite.removePersistentDomain(forName: suiteName) }
        let settings = SleepPlanDeviceSettings(defaults: suite)
        for kind in SleepPlanDeviceSettings.ReminderKind.allCases {
            settings.setReminder(kind, .init(isOn: true, leadMinutes: kind.defaultValue.leadMinutes))
        }

        let head = "\(scenario.rawValue) \(moment)"
        guard let reading = SleepPlanReading(in: context, settings: settings, mode: .table, now: now,
                                             calendar: calendar) else {
            return "\(head) no reading"
        }
        let plan = reading.plan
        let naps = plan.naps.map { nap in
            "\(nap.start)-\(nap.end)/\(nap.plannedMinutes.map(String.init) ?? "-"):\(nap.state)"
        }
        let chain = (SleepReminderSync.input(in: context, settings: settings, mode: .table, now: now,
                                             calendar: calendar)
            .map { SleepReminderPlan.make($0) { _ in "" } } ?? [])
            .map { reminder -> String in
                switch reminder.trigger {
                case .at: return "\(reminder.id)@\(minutes(reminder.fireDate))"
                case .daily(let daily): return "\(reminder.id)~\(daily)"
                case .after: return "\(reminder.id)>\(minutes(reminder.fireDate))"
                }
            }
        let fields: [String] = [
            "wake=\(plan.wakeMinutes)",
            "bed=\(plan.bedtimeMinutes)",
            "schedBed=\(plan.scheduleBedtimeMinutes)",
            "naps=[\(naps.joined(separator: ","))]",
            "next=\(plan.nextSleep.map { "\($0)" } ?? "-")",
            "overdue=\(plan.overdueMinutes.map(String.init) ?? "-")",
            "carry=\(plan.carryOverMinutes)",
            "added=\(plan.addedDaySleepMinutes)",
            "early=\(plan.earlyBedtime.map { "\($0.bedtimeMinutes):\($0.reason):\($0.applied)" } ?? "-")",
            "abandoned=\(plan.abandoned)",
            "notLogged=\(plan.seemsNotLogged)",
            "chain=[\(chain.joined(separator: ","))]",
        ]
        return "\(head) \(fields.joined(separator: " "))"
    }
}
