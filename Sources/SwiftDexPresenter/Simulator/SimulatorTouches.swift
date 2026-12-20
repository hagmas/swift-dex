import AppKit
import SimulatorBridge
import SwiftUI

/// What a drag on a simulator's screen means to the simulator.
enum ScreenTouch {
    /// How far up from the bottom a drag may start and still be a swipe from
    /// the bottom edge, which goes home: a fraction of the screen's height.
    static let bottomEdge: CGFloat = 0.03

    /// A point in a view showing the screen, from its top left, as fractions
    /// of the screen's width and height.
    ///
    /// A point off the screen is taken to its nearest edge.
    static func location(of point: CGPoint, in size: CGSize) -> CGPoint {
        guard size.width > 0, size.height > 0 else {
            return .zero
        }
        return CGPoint(
            x: min(max(point.x / size.width, 0), 1),
            y: min(max(point.y / size.height, 0), 1)
        )
    }

    /// The edge a touch starting at the given location starts from.
    static func edge(startingAt location: CGPoint) -> SimulatorScreenEdge {
        location.y >= 1 - bottomEdge ? .bottom : .none
    }
}

/// The view the screen is shown in, which passes the mouse on as a finger,
/// and shows where the finger is, for the audience to see, as the Simulator
/// app shows touches.
///
/// The mouse is read here, in AppKit, rather than with a SwiftUI gesture,
/// because a gesture misses the click that brings its window to the front:
/// in a talk the console window is often in front, and the first touch on
/// the phone would be lost.
final class SimulatorScreenView: NSView {
    private let link: SimulatorLink

    /// The edge the touch going on started from, while one is.
    private var edge: SimulatorScreenEdge?

    /// Where the finger is, drawn over the screen while it is down.
    private let dot = CAShapeLayer()

    init(link: SimulatorLink) {
        self.link = link
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A drag on the screen is a finger's, never the window's.
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        let location = location(of: event)
        let started = ScreenTouch.edge(startingAt: location)
        edge = started
        link.touch(.began, at: location, from: started)
        showDot(at: location)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let edge else {
            return
        }
        let location = location(of: event)
        link.touch(.moved, at: location, from: edge)
        showDot(at: location)
    }

    override func mouseUp(with event: NSEvent) {
        guard let edge else {
            return
        }
        link.touch(.ended, at: location(of: event), from: edge)
        self.edge = nil
        showDot(at: nil)
    }

    private func location(of event: NSEvent) -> CGPoint {
        ScreenTouch.location(of: convert(event.locationInWindow, from: nil), in: bounds.size)
    }

    /// Draws the dot at a location on the screen, or takes it away.
    private func showDot(at location: CGPoint?) {
        guard let layer else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let location {
            if dot.superlayer !== layer {
                dot.fillColor = NSColor.gray.withAlphaComponent(0.55).cgColor
                dot.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor
                layer.addSublayer(dot)
            }
            let diameter = bounds.width * 0.11
            dot.lineWidth = diameter * 0.05
            dot.path = CGPath(
                ellipseIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)
                    .insetBy(dx: dot.lineWidth / 2, dy: dot.lineWidth / 2),
                transform: nil
            )
            dot.frame = CGRect(
                x: location.x * bounds.width - diameter / 2,
                y: location.y * bounds.height - diameter / 2,
                width: diameter,
                height: diameter
            )
        }
        else {
            dot.removeFromSuperlayer()
        }
        CATransaction.commit()
    }
}
