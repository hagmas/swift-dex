import CoreGraphics
import XCTest

@testable import SwiftDexPresenter

final class SideBySideLayoutTests: XCTestCase {
    private let viewport = CGSize(width: 1600, height: 900)
    private let phone = DeviceFrame(
        family: .phone,
        screenSize: CGSize(width: 1206, height: 2622),
        cornerRadiusFraction: 0.15
    )
    private let tablet = DeviceFrame(
        family: .tablet,
        screenSize: CGSize(width: 1668, height: 2420),
        cornerRadiusFraction: 0.04
    )
    private let duo = DeviceFrame(
        family: .phone,
        screenSize: CGSize(width: 2007, height: 2853),
        cornerRadiusFraction: 0.05,
        cover: DeviceFrame.Cover(screenSize: CGSize(width: 1398, height: 2034))
    )

    private var layout: BesideSlidesLayout { BesideSlidesLayout(viewport: viewport) }

    /// The device as it is drawn in the column, at rest where `turns` is whole
    /// and part way to the next quarter turn where it is not.
    private func drawn(_ frame: DeviceFrame, turns: Double, hinge: Double) -> SimulatorDeviceGeometry {
        let from = frame.screenWidth(fitting: layout.column.size, quarterTurns: Int(turns.rounded(.down)))
        let to = frame.screenWidth(fitting: layout.column.size, quarterTurns: Int(turns.rounded(.up)))
        return SimulatorDeviceGeometry(
            frame: frame,
            screenWidth: from + (to - from) * turns.truncatingRemainder(dividingBy: 1),
            turns: turns,
            hinge: hinge
        )
        .narrowed(to: layout.column.width)
    }

    func test_theSlidesAndTheDemo_haveHalfEach() {
        XCTAssertEqual(layout.slides.width, layout.column.width, accuracy: 0.001)
        XCTAssertLessThan(layout.slides.maxX, viewport.width / 2)
        XCTAssertGreaterThan(layout.column.minX, viewport.width / 2)
    }

    func test_theDevice_isNeverWiderThanItsColumn_howeverItIsTurnedAndFolded() {
        for frame in [phone, tablet, duo] {
            for turns in stride(from: 0.0, through: 4, by: 0.125) {
                for hinge in stride(from: 0.0, through: 180, by: 15) {
                    let width = drawn(frame, turns: turns, hinge: hinge).screenWidth
                    XCTAssertGreaterThan(width, 0)
                    XCTAssertLessThanOrEqual(
                        width * frame.width(turns: turns, hinge: hinge),
                        layout.column.width + 0.001
                    )
                }
            }
        }
    }

    func test_folding_doesNotChangeTheSizeADeviceIsDrawn() {
        for turns in [0.0, 1, 2, 3] {
            let open = drawn(duo, turns: turns, hinge: 180).screenWidth
            for hinge in stride(from: 0.0, through: 180, by: 5) {
                XCTAssertEqual(drawn(duo, turns: turns, hinge: hinge).screenWidth, open, accuracy: 0.001)
            }
        }
    }

    func test_aFoldingDevice_staysClearOfTheSlides_thoughItsEdgesLookLarger() {
        let gap = layout.column.minX - layout.slides.maxX
        for hinge in stride(from: 0.0, through: 180, by: 5) {
            let width = drawn(duo, turns: 1, hinge: hinge).screenWidth
            let across = duo.uprightSize.height * DeviceLayers.apparentSize(hinge: hinge).height * width
            XCTAssertLessThan((across - layout.column.width) / 2, gap / 2)
        }
    }

    func test_aFoldingDevice_looksHalfAsTall_closed() {
        XCTAssertEqual(DeviceLayers.apparentSize(hinge: 180).height, 1, accuracy: 0.001)
        XCTAssertEqual(DeviceLayers.apparentSize(hinge: 0).height, 0.5, accuracy: 0.001)
    }
}
