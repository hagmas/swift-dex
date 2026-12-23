import XCTest

@testable import SwiftDexPresenter

final class SimulatorFoldTests: XCTestCase {
    // Until an angle is asked for, the screen lit says whether the device is
    // closed or open.

    func test_theFirstScreenLit_saysHowItIsFolded() {
        var closed = SimulatorFold()
        closed.lit(.cover)
        XCTAssertEqual(closed.hinge, 0)

        var open = SimulatorFold()
        open.lit(.inner)
        XCTAssertEqual(open.hinge, 180)
    }

    func test_aScreenLit_leavesTheAngleAskedFor() {
        var fold = SimulatorFold()
        fold.open(to: 135)
        fold.lit(.inner)
        XCTAssertEqual(fold.hinge, 135)
    }

    func test_theAngle_isKeptBetweenClosedAndFlat() {
        var fold = SimulatorFold()
        fold.open(to: 200)
        XCTAssertEqual(fold.hinge, 180)
        fold.open(to: -10)
        XCTAssertEqual(fold.hinge, 0)
    }
}
