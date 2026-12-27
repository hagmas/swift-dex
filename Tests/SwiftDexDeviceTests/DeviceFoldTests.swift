import XCTest

@testable import SwiftDexDevice

final class DeviceFoldTests: XCTestCase {
    // Until an angle is asked for, the device says how far it is open.

    func test_untilAnAngleIsAskedFor_theDeviceSaysHowItIsFolded() {
        var fold = DeviceFold()
        fold.found(0)
        XCTAssertEqual(fold.hinge, 0)
        fold.found(135)
        XCTAssertEqual(fold.hinge, 135)
        fold.found(180)
        XCTAssertEqual(fold.hinge, 180)
    }

    func test_whatTheDeviceSays_leavesTheAngleAskedFor() {
        var fold = DeviceFold()
        fold.open(to: 110)
        fold.found(135)
        XCTAssertEqual(fold.hinge, 110)
    }

    func test_theAngle_isKeptBetweenClosedAndFlat() {
        var fold = DeviceFold()
        fold.open(to: 200)
        XCTAssertEqual(fold.hinge, 180)
        fold.open(to: -10)
        XCTAssertEqual(fold.hinge, 0)
    }
}
