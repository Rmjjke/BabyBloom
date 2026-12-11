import XCTest
@testable import BabyBloom

/// The release flag's launch argument, its App Group copy and the retired keys.
final class ReleaseFlagTests: XCTestCase {

    private var suite: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "ReleaseFlagTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func flag(compiledDefault: Bool = false, launchArgument: String? = nil) -> ReleaseFlag {
        if let launchArgument { suite.set(launchArgument, forKey: "BBTestRelease") }
        return ReleaseFlag(argument: "BBTestRelease", mirrorKey: "bb.testRelease.enabled",
                           compiledDefault: compiledDefault, launchArguments: suite)
    }

    func testTheLaunchArgumentReadsOnAndOffInAnySpelling() {
        XCTAssertEqual(ReleaseFlag.resolve(argument: nil, default: true), true)
        XCTAssertEqual(ReleaseFlag.resolve(argument: nil, default: false), false)
        for on in ["on", "ON", "true", "yes", "1"] {
            XCTAssertEqual(ReleaseFlag.resolve(argument: on, default: false), true, on)
        }
        for off in ["off", "Off", "false", "no", "0"] {
            XCTAssertEqual(ReleaseFlag.resolve(argument: off, default: true), false, off)
        }
        // A typo is not "off": the launch traps instead of running the wrong app.
        XCTAssertNil(ReleaseFlag.resolve(argument: "onn", default: false))
    }

    /// The simulator's lever wins over the compiled default; without it the default holds.
    func testTheLaunchArgumentOverridesTheCompiledDefault() {
        XCTAssertFalse(flag().isOn)
        XCTAssertTrue(flag(launchArgument: "on").isOn)
        XCTAssertFalse(flag(compiledDefault: true, launchArgument: "off").isOn)
    }

    /// The widget reads the copy; before the app's first launch there is none.
    func testTheWidgetReadsTheMirroredFlag() {
        let flag = flag(launchArgument: "on")
        XCTAssertFalse(flag.read(from: suite), "no copy yet: the compiled default")
        suite.set(false, forKey: flag.mirrorKey)
        XCTAssertFalse(flag.read(from: suite))
        ReleaseFlag.mirrorAll(into: suite, flags: [flag])
        XCTAssertEqual(suite.object(forKey: flag.mirrorKey) as? Bool, true,
                       "the launch's value replaces a previous launch's")
    }

    /// 1.6's flag ships off, is the one in force, and has a key of its own.
    func testTheRhythmFlagIsCompiledOffAndMirrored() {
        XCTAssertFalse(ReleaseFlag.rhythm.compiledDefault)
        XCTAssertEqual(ReleaseFlag.all.map(\.argument), ["BBRhythm"])
        XCTAssertEqual(ReleaseFlag.rhythm.mirrorKey, "bb.rhythm.enabled")
        XCTAssertFalse(ReleaseFlag.retiredMirrorKeys.contains(ReleaseFlag.rhythm.mirrorKey))
    }

    /// The same lever, on its own key: on, off, and a typo that traps.
    func testTheRhythmLeverReadsOnOffAndRefusesATypo() {
        func rhythm(_ value: String) -> ReleaseFlag {
            suite.set(value, forKey: ReleaseFlag.rhythm.argument)
            return ReleaseFlag(argument: ReleaseFlag.rhythm.argument, mirrorKey: ReleaseFlag.rhythm.mirrorKey,
                               compiledDefault: ReleaseFlag.rhythm.compiledDefault, launchArguments: suite)
        }
        XCTAssertTrue(rhythm("on").isOn)
        XCTAssertFalse(rhythm("off").isOn)
        XCTAssertNil(ReleaseFlag.resolve(argument: "of", default: ReleaseFlag.rhythm.compiledDefault),
                     "a typo resolves to nothing, which the launch turns into a trap")
        ReleaseFlag.mirrorAll(into: suite, flags: [rhythm("on")])
        XCTAssertEqual(suite.object(forKey: "bb.rhythm.enabled") as? Bool, true)
    }

    /// A parent updating from 1.5 keeps no copy of its retired flag in the App Group.
    func testALaunchRemovesTheRetiredCopies() {
        suite.set(true, forKey: "bb.dayPlan.enabled")
        ReleaseFlag.mirrorAll(into: suite, flags: [])
        XCTAssertNil(suite.object(forKey: "bb.dayPlan.enabled"))
    }
}
