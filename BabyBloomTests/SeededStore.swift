import XCTest
import SwiftData
@testable import BabyBloom

#if targetEnvironment(simulator)
/// A seed scenario written into an in-memory store at one moment, the way the
/// app seeds it at launch. The models read their values through the
/// container, so keep this value as long as the test reads them.
@MainActor
struct SeededStore {
    let container: ModelContainer
    let baby: Baby
    let now: Date
    var context: ModelContext { container.mainContext }
    var terms: SleepBabyTerms { baby.sleepTerms }

    /// - Parameter time: the moment, as `-BBNow` takes it.
    init(_ scenario: SeedScenario, at time: String) throws {
        now = try XCTUnwrap(AppClock.parse(time))
        container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        scenario.seedDayPlan(into: container.mainContext, now: now)
        baby = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<Baby>()).first)
    }

    /// Every sleep, oldest first.
    func entries() throws -> [SleepEntry] {
        try context.fetch(FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)]))
    }
}
#endif
