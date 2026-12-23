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

    /// The device resting, in the room it needs.
    private func resting(_ frame: DeviceFrame, turns: Int = 0, hinge: Double = 180) -> SideBySideLayout {
        layout(frame, for: SideBySidePose(quarterTurns: turns, hinge: hinge), turns: Double(turns), hinge: hinge)
    }

    /// The device as it is turned and folded, in the room made for a pose.
    private func layout(
        _ frame: DeviceFrame,
        for pose: SideBySidePose,
        turns: Double,
        hinge: Double
    ) -> SideBySideLayout {
        SideBySideLayout(
            viewport: viewport,
            frame: frame,
            columnWidth: SideBySideLayout.columnWidth(for: pose, frame: frame, viewport: viewport),
            turns: turns,
            hinge: hinge
        )
    }

    func test_theDevice_staysInItsColumn_howeverItIsTurnedAndFolded() {
        for frame in [phone, tablet, duo] {
            for pose in [0, 1].flatMap({ turns in
                [0.0, 180].map { SideBySidePose(quarterTurns: turns, hinge: $0) }
            }) {
                for turns in stride(from: 0.0, through: 4, by: 0.125) {
                    for hinge in stride(from: 0.0, through: 180, by: 15) {
                        let layout = layout(frame, for: pose, turns: turns, hinge: hinge)
                        let footprint = SideBySideLayout.footprint(of: frame, turns: turns, hinge: hinge)
                        XCTAssertLessThanOrEqual(
                            footprint.width * layout.screenWidth,
                            layout.column.width + 0.001
                        )
                        XCTAssertLessThanOrEqual(
                            footprint.height * layout.screenWidth,
                            layout.column.height + 0.001
                        )
                        XCTAssertGreaterThanOrEqual(layout.column.minX, viewport.width / 2)
                        XCTAssertLessThan(layout.slides.maxX, layout.column.minX)
                    }
                }
            }
        }
    }

    func test_anUprightPhone_takesOnlyTheWidthItNeeds() {
        let layout = resting(phone)
        XCTAssertLessThan(layout.column.width, viewport.width / 3)
        XCTAssertGreaterThan(layout.slides.width, viewport.width * 0.6)
    }

    func test_closingADevice_givesTheSlidesMoreRoom() {
        XCTAssertGreaterThan(
            resting(duo, turns: 1, hinge: 0).slides.width,
            resting(duo, turns: 1).slides.width
        )
    }

    func test_aHalfOpenDevice_keepsTheRoomItHasOpen() {
        XCTAssertEqual(resting(duo, turns: 1, hinge: 135).slides, resting(duo, turns: 1).slides)
    }

    func test_aFoldingDevice_looksHalfAsTall_closed() {
        XCTAssertEqual(DeviceLayers.apparentSize(hinge: 180).height, 1, accuracy: 0.001)
        XCTAssertEqual(DeviceLayers.apparentSize(hinge: 0).height, 0.5, accuracy: 0.001)
    }

    func test_aMove_isAwaitedInThePoseItEndsIn() {
        let upright = SideBySidePose(quarterTurns: 0, hinge: 180)
        XCTAssertEqual(SimulatorMove.turn.pose(from: upright), SideBySidePose(quarterTurns: 1, hinge: 180))
        XCTAssertEqual(SimulatorMove.fold(0).pose(from: upright), SideBySidePose(quarterTurns: 0, hinge: 0))
        XCTAssertEqual(SimulatorMove.fold(135).pose(from: upright), upright)
    }
}
