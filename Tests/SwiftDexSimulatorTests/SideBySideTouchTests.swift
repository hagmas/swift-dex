import AppKit
import SwiftUI
import XCTest

@testable import SwiftDexDevice
@testable import SwiftDexPresenter
@testable import SwiftDexSimulator

/// Where a click lands while the simulator is over or beside the slides.
@MainActor
final class SideBySideTouchTests: XCTestCase {
    private let viewport = CGSize(width: 1600, height: 900)

    // The slides are drawn small, but laid out over the whole stage, the
    // device included.

    func test_aClickOnTheDevice_reachesIt_pastTheSlides() throws {
        let window = window(.besideSlides)
        let layout = BesideSlidesLayout(viewport: viewport)
        // Clear of the notice in the middle that no simulator is connected.
        let point = CGPoint(x: layout.column.midX, y: layout.column.minY + layout.column.height / 4)
        let hit = try XCTUnwrap(window.contentView).hitTest(point)
        XCTAssertTrue(hit is DeviceLayerView, "\(String(describing: hit))")
    }

    func test_aClickOnTheDevice_reachesIt_overTheSlides() throws {
        let hit = try XCTUnwrap(window(.overSlides).contentView)
            .hitTest(CGPoint(x: viewport.width / 2, y: viewport.height / 4))
        XCTAssertTrue(hit is DeviceLayerView, "\(String(describing: hit))")
    }

    private func window(_ style: DemoStyle) -> NSWindow {
        let content = DemoStage(
            demo: SimulatorDemo(SimulatorDevice(id: "demo", name: "iPhone", runtimeName: "iOS")),
            style: style,
            isPresented: true
        ) {
            Color.white
                .contentShape(Rectangle())
                .onTapGesture {}
        }
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: viewport),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: content.frame(width: viewport.width, height: viewport.height))
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        return window
    }
}
