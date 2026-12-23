import QuartzCore
import SimulatorBridge
import XCTest

@testable import SwiftDexPresenter

@MainActor
final class DeviceLayersTests: XCTestCase {
    private let phone = DeviceFrame(
        family: .phone,
        screenSize: CGSize(width: 1000, height: 2000),
        cornerRadiusFraction: 0.1
    )

    private let duo = DeviceFrame(
        family: .phone,
        screenSize: CGSize(width: 1000, height: 1400),
        cornerRadiusFraction: 0.05,
        cover: DeviceFrame.Cover(screenSize: CGSize(width: 700, height: 1000))
    )

    /// The device in the middle of a space, as the view showing it holds it.
    private func device(
        _ frame: DeviceFrame,
        turns: Double = 0,
        hinge: Double = 180
    ) -> (space: CALayer, device: DeviceLayers) {
        let space = CALayer()
        space.bounds = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let device = DeviceLayers()
        space.addSublayer(device.layer)
        device.layer.position = CGPoint(x: 500, y: 500)
        device.lay(frame, screenWidth: 200, turns: turns, hinge: hinge)
        return (space, device)
    }

    func test_theScreen_isInTheMiddle_atTheGivenWidth() throws {
        let (space, device) = device(phone)
        let touched = try XCTUnwrap(device.screen(at: CGPoint(x: 500, y: 500), from: space))
        XCTAssertEqual(touched.layer.bounds.size, CGSize(width: 200, height: 400))
        XCTAssertEqual(touched.location.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(touched.location.y, 0.5, accuracy: 0.001)
    }

    func test_aPointOffTheScreen_isOnNoScreen() {
        let (space, device) = device(phone)
        XCTAssertNil(device.screen(at: CGPoint(x: 900, y: 500), from: space))
    }

    // Turned a quarter turn clockwise, the screen's top is on the right, so a
    // point just right of the middle is near the upright screen's top.

    func test_aPointOnATurnedDevice_isFoundOnTheUprightScreen() throws {
        let (space, device) = device(phone, turns: 1)
        let touched = try XCTUnwrap(device.screen(at: CGPoint(x: 680, y: 500), from: space))
        XCTAssertEqual(touched.location.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(touched.location.y, 0.05, accuracy: 0.001)
        XCTAssertEqual(touched.quarterTurns, 1)
    }

    func test_aPointPartWayThroughATurn_isFoundOnTheScreenAsDrawn() throws {
        let (space, device) = device(phone, turns: 0.5)
        // An eighth of a turn clockwise: the screen's top is up and to the right.
        let reach = 180 / 2.0.squareRoot()
        let touched = try XCTUnwrap(device.screen(at: CGPoint(x: 500 + reach, y: 500 - reach), from: space))
        XCTAssertEqual(touched.location.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(touched.location.y, 0.05, accuracy: 0.001)
    }

    func test_aFingerSlidingOffTheScreen_staysOnItsEdge() {
        let (space, device) = device(phone)
        let screen = device.innerScreens[0]
        let touched = device.screenPoint(CGPoint(x: 900, y: 500), from: space, on: screen)
        XCTAssertEqual(touched.location, CGPoint(x: 1, y: 0.5))
    }

    // A device that folds, open flat, shows its inner screen across both
    // halves: a point below the hinge is on the surface's lower half.

    func test_aPointBelowTheHinge_isOnTheLowerHalfOfTheInnerScreen() throws {
        let (space, device) = device(duo)
        let touched = try XCTUnwrap(device.screen(at: CGPoint(x: 500, y: 570), from: space))
        XCTAssertFalse(touched.isCover)
        XCTAssertEqual(touched.location.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(touched.location.y, 0.75, accuracy: 0.001)
    }

    func test_aPointAboveTheHinge_isOnTheUpperHalfOfTheInnerScreen() throws {
        let (space, device) = device(duo)
        let touched = try XCTUnwrap(device.screen(at: CGPoint(x: 500, y: 430), from: space))
        XCTAssertEqual(touched.location.y, 0.25, accuracy: 0.001)
    }

    func test_aClosedDevice_showsItsOuterScreen_turnedAsItStandsOnTheDevice() throws {
        let (space, device) = device(duo, turns: 1, hinge: 0)
        XCTAssertTrue(device.showsCover)
        let touched = try XCTUnwrap(device.screen(at: CGPoint(x: 500, y: 500), from: space))
        XCTAssertTrue(touched.isCover)
        XCTAssertEqual(touched.location.x, 0.5, accuracy: 0.01)
        XCTAssertEqual(touched.location.y, 0.5, accuracy: 0.01)
        XCTAssertEqual(touched.quarterTurns, 0)
    }

    func test_aHalfOpenDevice_showsItsInnerScreen() {
        let (_, device) = device(duo, hinge: 135)
        XCTAssertFalse(device.showsCover)
    }

    func test_folding_sharesTheFoldDownToUpright_thenTurnsOneHalfOver() {
        XCTAssertEqual(DeviceLayers.tilts(hinge: 180).top, 0)
        XCTAssertEqual(DeviceLayers.tilts(hinge: 180).bottom, 0)
        XCTAssertEqual(DeviceLayers.tilts(hinge: 90).top, 45)
        XCTAssertEqual(DeviceLayers.tilts(hinge: 90).bottom, 45)
        XCTAssertEqual(DeviceLayers.tilts(hinge: 0).top, 0)
        XCTAssertEqual(DeviceLayers.tilts(hinge: 0).bottom, 180)
    }
}
