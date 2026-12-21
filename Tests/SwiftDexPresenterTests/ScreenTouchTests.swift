import SimulatorBridge
import XCTest

@testable import SwiftDexPresenter

final class ScreenTouchTests: XCTestCase {
    private let size = CGSize(width: 200, height: 400)

    func test_aPoint_isAFractionOfTheScreen_fromTheTopLeft() {
        XCTAssertEqual(ScreenTouch.location(of: CGPoint(x: 50, y: 300), in: size), CGPoint(x: 0.25, y: 0.75))
    }

    func test_aPointOffTheScreen_isTakenToItsEdge() {
        XCTAssertEqual(ScreenTouch.location(of: CGPoint(x: -20, y: 500), in: size), CGPoint(x: 0, y: 1))
    }

    func test_aScreenWithNoSize_hasEveryPointAtItsCorner() {
        XCTAssertEqual(ScreenTouch.location(of: CGPoint(x: 10, y: 10), in: .zero), .zero)
    }

    func test_aTouch_startingAtTheBottom_isFromTheBottomEdge() {
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.5, y: 0.99), quarterTurns: 0), .bottom)
    }

    func test_aTouch_startingAboveTheBottom_isFromNoEdge() {
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.5, y: 0.9), quarterTurns: 0), .none)
    }

    // A screen turned a quarter turn clockwise shows the device's top on its
    // right, and its right side at the bottom.

    func test_aTouch_startingAtTheBottomOfATurnedScreen_isFromTheDevicesSide() {
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.99, y: 0.5), quarterTurns: 1), .right)
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.5, y: 0.01), quarterTurns: 2), .top)
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.01, y: 0.5), quarterTurns: -1), .left)
    }

    func test_aTouch_atTheDevicesBottom_onATurnedScreen_isFromNoEdge() {
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.5, y: 0.99), quarterTurns: 1), .none)
    }

    func test_theBottomAsShown_isTheDevicesEdgeThatIsDown() {
        XCTAssertEqual(ScreenTouch.upright(.bottom, quarterTurns: 0), .bottom)
        XCTAssertEqual(ScreenTouch.upright(.bottom, quarterTurns: 1), .right)
        XCTAssertEqual(ScreenTouch.upright(.bottom, quarterTurns: 2), .top)
        XCTAssertEqual(ScreenTouch.upright(.bottom, quarterTurns: 3), .left)
        XCTAssertEqual(ScreenTouch.upright(.none, quarterTurns: 1), .none)
    }

    func test_turningCounterclockwise_goesRoundTheFourWaysUp() {
        var orientation = SimulatorScreenOrientation.portrait
        var turns: [Int] = []
        for _ in 0..<4 {
            orientation = orientation.turnedCounterclockwise
            turns.append(orientation.quarterTurns)
        }
        XCTAssertEqual(turns, [3, 2, 1, 0])
    }

    func test_aDevice_fitsTheSpace_whicheverWayItIsTurned() {
        let frame = DeviceFrame(family: .tablet, screenSize: CGSize(width: 1000, height: 1500), cornerRadiusFraction: 0.05)
        let space = CGSize(width: 1600, height: 900)
        for turns in [0, 1] {
            let width = frame.screenWidth(fitting: space, quarterTurns: turns)
            let upright = CGSize(width: frame.uprightSize.width * width, height: frame.uprightSize.height * width)
            let shown = turns == 1 ? CGSize(width: upright.height, height: upright.width) : upright
            XCTAssertLessThanOrEqual(shown.width, space.width + 0.001)
            XCTAssertLessThanOrEqual(shown.height, space.height + 0.001)
            XCTAssertTrue(abs(shown.width - space.width) < 0.001 || abs(shown.height - space.height) < 0.001)
        }
    }
}
