import XCTest
@testable import BabyBloom

extension XCTestCase {
    /// Sets the 1.6 flag for this test only. Unit tests otherwise run with
    /// the compiled default (off), since no launch argument reaches them.
    func forceRhythm(_ on: Bool) {
        let argument = ReleaseFlag.rhythm.argument
        ReleaseFlag.forced[argument] = on
        addTeardownBlock { ReleaseFlag.forced[argument] = nil }
    }
}
