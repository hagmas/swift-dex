import XCTest

@testable import SwiftDexPresenter

final class SimulatorFoldTests: XCTestCase {
    func test_untilTheDeviceSaysWhichScreenItLit_noScreenIsSettled() {
        XCTAssertNil(SimulatorFold().settledScreen)
    }

    // Until an angle is asked for, the screen lit says whether the device is
    // closed or open.

    func test_theFirstScreenLit_saysHowItIsFolded() {
        var closed = SimulatorFold()
        closed.lit(.cover)
        XCTAssertEqual(closed.hinge, 0)
        XCTAssertEqual(closed.settledScreen, .cover)

        var open = SimulatorFold()
        open.lit(.inner)
        XCTAssertEqual(open.hinge, 180)
        XCTAssertEqual(open.settledScreen, .inner)
    }

    func test_closing_noScreenIsSettled_untilTheOuterOneIsLit() {
        var fold = SimulatorFold()
        fold.lit(.inner)
        fold.open(to: 0)
        XCTAssertTrue(fold.usesCover)
        XCTAssertNil(fold.settledScreen)
        fold.lit(.cover)
        XCTAssertEqual(fold.settledScreen, .cover)
    }

    func test_aScreenLit_leavesTheAngleAskedFor() {
        var fold = SimulatorFold()
        fold.open(to: 135)
        fold.lit(.inner)
        XCTAssertEqual(fold.hinge, 135)
        XCTAssertEqual(fold.settledScreen, .inner)
    }

    func test_theAngle_isKeptBetweenClosedAndFlat() {
        var fold = SimulatorFold()
        fold.open(to: 200)
        XCTAssertEqual(fold.hinge, 180)
        fold.open(to: -10)
        XCTAssertEqual(fold.hinge, 0)
    }
}
