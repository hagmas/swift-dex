import XCTest

@testable import SwiftDexAndroid

final class AndroidMarkTests: XCTestCase {
    func test_theRobot_fillsItsSize_andNoMore() {
        let bounds = AndroidMark.path.boundingBoxOfPath

        XCTAssertTrue(CGRect(origin: .zero, size: AndroidMark.size).insetBy(dx: -0.05, dy: -0.05).contains(bounds))
        XCTAssertEqual(bounds.width, AndroidMark.size.width, accuracy: 0.1)
        XCTAssertEqual(bounds.height, AndroidMark.size.height, accuracy: 0.1)
    }

    func test_itsEyes_areSeenThrough() {
        XCTAssertFalse(AndroidMark.path.contains(CGPoint(x: 6, y: 9)))
        XCTAssertFalse(AndroidMark.path.contains(CGPoint(x: 16, y: 9)))
        XCTAssertTrue(AndroidMark.path.contains(CGPoint(x: 11, y: 9)))
    }

    /// A menu draws only a template in its text's colour.
    func test_itTakesTheColourOfWhereItIs() {
        XCTAssertTrue(AndroidMark.template(width: 18).isTemplate)
    }
}
