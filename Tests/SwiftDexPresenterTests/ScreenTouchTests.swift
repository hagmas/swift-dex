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
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.5, y: 0.99)), .bottom)
    }

    func test_aTouch_startingAboveTheBottom_isFromNoEdge() {
        XCTAssertEqual(ScreenTouch.edge(startingAt: CGPoint(x: 0.5, y: 0.9)), .none)
    }
}
