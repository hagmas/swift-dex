import SimulatorBridge
import XCTest

@testable import SwiftDexPresenter

final class SimulatorFoldTests: XCTestCase {
    // Until an angle is asked for, the device says how far it is open.

    func test_untilAnAngleIsAskedFor_theDeviceSaysHowItIsFolded() {
        var fold = SimulatorFold()
        fold.found(.closed)
        XCTAssertEqual(fold.hinge, 0)
        fold.found(.partlyOpen)
        XCTAssertEqual(fold.hinge, 135)
        fold.found(.flat)
        XCTAssertEqual(fold.hinge, 180)
    }

    func test_whatTheDeviceSays_leavesTheAngleAskedFor() {
        var fold = SimulatorFold()
        fold.open(to: 110)
        fold.found(.partlyOpen)
        XCTAssertEqual(fold.hinge, 110)
    }

    func test_theAngle_isKeptBetweenClosedAndFlat() {
        var fold = SimulatorFold()
        fold.open(to: 200)
        XCTAssertEqual(fold.hinge, 180)
        fold.open(to: -10)
        XCTAssertEqual(fold.hinge, 0)
    }
}
