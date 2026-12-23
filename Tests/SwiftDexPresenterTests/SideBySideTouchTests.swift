import AppKit
import SwiftUI
import XCTest

@testable import SwiftDexPresenter

/// Where a click lands while the simulator is beside the slides.
@MainActor
final class SideBySideTouchTests: XCTestCase {
    private let viewport = CGSize(width: 1600, height: 900)

    // The slides are drawn small, but laid out over the whole stage, the
    // device included.

    func test_aClickOnTheDevice_reachesIt_pastTheSlides() throws {
        let window = window(isPresented: true)
        let frame = DeviceFrame(of: nil)
        let layout = SideBySideLayout(
            viewport: viewport,
            frame: frame,
            columnWidth: SideBySideLayout.columnWidth(
                for: SideBySidePose(quarterTurns: 0, hinge: 180),
                frame: frame,
                viewport: viewport
            ),
            turns: 0,
            hinge: 180
        )
        // Clear of the notice in the middle that no simulator is connected.
        let point = CGPoint(x: layout.column.midX, y: layout.column.minY + layout.column.height / 4)
        let hit = try XCTUnwrap(window.contentView).hitTest(point)
        XCTAssertTrue(hit is SimulatorDeviceLayerView, "\(String(describing: hit))")
    }

    private func window(isPresented: Bool) -> NSWindow {
        let content = SideBySide(link: nil, isPresented: isPresented) {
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
