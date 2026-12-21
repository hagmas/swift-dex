import QuartzCore
import SimulatorBridge
import XCTest

@testable import SwiftDexPresenter

@MainActor
final class DeviceLayersTests: XCTestCase {
    private let frame = DeviceFrame(
        family: .phone,
        screenSize: CGSize(width: 1000, height: 2000),
        cornerRadiusFraction: 0.1
    )

    /// The device in the middle of a space, as the view showing it holds it.
    private func device(turns: Double) -> (space: CALayer, device: DeviceLayers) {
        let space = CALayer()
        space.bounds = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let device = DeviceLayers()
        space.addSublayer(device.layer)
        device.layer.position = CGPoint(x: 500, y: 500)
        device.lay(frame, screenWidth: 200, turns: turns)
        return (space, device)
    }

    func test_theScreen_isInTheMiddle_atTheGivenWidth() {
        let (space, device) = device(turns: 0)
        XCTAssertEqual(device.screen.bounds.size, CGSize(width: 200, height: 400))
        let middle = device.screen.convert(CGPoint(x: 500, y: 500), from: space)
        XCTAssertEqual(middle.x, 100, accuracy: 0.001)
        XCTAssertEqual(middle.y, 200, accuracy: 0.001)
    }

    // Turned a quarter turn clockwise, the screen's top is on the right, so a
    // point just right of the middle is near the upright screen's top.

    func test_aPointOnATurnedDevice_isFoundOnTheUprightScreen() {
        let (space, device) = device(turns: 1)
        let point = device.screen.convert(CGPoint(x: 680, y: 500), from: space)
        XCTAssertEqual(point.x, 100, accuracy: 0.001)
        XCTAssertEqual(point.y, 20, accuracy: 0.001)
    }

    func test_aPointPartWayThroughATurn_isFoundOnTheScreenAsDrawn() {
        let (space, device) = device(turns: 0.5)
        // An eighth of a turn clockwise: the screen's top is up and to the right.
        let reach = 180 / 2.0.squareRoot()
        let point = device.screen.convert(CGPoint(x: 500 + reach, y: 500 - reach), from: space)
        XCTAssertEqual(point.x, 100, accuracy: 0.001)
        XCTAssertEqual(point.y, 20, accuracy: 0.001)
    }

    func test_aDevicesButtons_areMadeAgain_onlyForAnotherDevice() {
        let (_, device) = device(turns: 0)
        let count = device.layer.sublayers?.count
        device.lay(frame, screenWidth: 300, turns: 1)
        XCTAssertEqual(device.layer.sublayers?.count, count)
        let tablet = DeviceFrame(family: .tablet, screenSize: CGSize(width: 1000, height: 1500), cornerRadiusFraction: 0.05)
        device.lay(tablet, screenWidth: 300, turns: 0)
        XCTAssertNotEqual(device.layer.sublayers?.count, count)
    }
}
