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

    /// The edge a touch starting at the given location on the device's
    /// upright screen starts from, when the screen is shown turned the given
    /// quarter turns clockwise: the edge that is shown at the bottom.
    static func edge(startingAt location: CGPoint, quarterTurns: Int) -> SimulatorScreenEdge {
        let bottom = upright(.bottom, quarterTurns: quarterTurns)
        let isNear =
            switch bottom {
            case .top: location.y <= bottomEdge
            case .left: location.x <= bottomEdge
            case .right: location.x >= 1 - bottomEdge
            default: location.y >= 1 - bottomEdge
            }
        return isNear ? bottom : .none
    }

    /// An edge of the screen as it is shown, turned the given quarter turns
    /// clockwise, as the edge of the device's upright screen.
    static func upright(_ edge: SimulatorScreenEdge, quarterTurns: Int) -> SimulatorScreenEdge {
        // The edges clockwise from the top, as the surface has them.
        let clockwise: [SimulatorScreenEdge] = [.top, .right, .bottom, .left]
        guard let index = clockwise.firstIndex(of: edge) else {
            return edge
        }
        return clockwise[(((index - quarterTurns) % 4) + 4) % 4]
    }
}

/// The view the screen is shown in, which passes the mouse on as a finger,
/// and shows where the finger is, for the audience to see, as the Simulator
/// app shows touches.
///
/// The mouse is read here, in AppKit, rather than with a SwiftUI gesture,
/// because a gesture misses the click that brings its window to the front:
/// in a talk the console window is often in front, and the first touch on
/// the device would be lost.
final class SimulatorScreenView: NSView {
    private let link: SimulatorLink

    /// The layer the surface is shown in: upright, as the device draws it,
    /// and turned with the device.
    let surfaceLayer = CALayer()

    /// Where the screen is drawn now.
    private var geometry: SimulatorScreenGeometry?

    /// The edge the touch going on started from, while one is.
    private var edge: SimulatorScreenEdge?

    /// Where the finger is, drawn over the screen while it is down.
    private let dot = CAShapeLayer()

    init(link: SimulatorLink) {
        self.link = link
        super.init(frame: .zero)
        wantsLayer = true
        surfaceLayer.contentsGravity = .resize
        surfaceLayer.masksToBounds = true
        surfaceLayer.cornerCurve = .continuous
        layer?.addSublayer(surfaceLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }

    /// Draws the screen as the geometry says, at once: a turn is animated by
    /// being given one geometry after another.
    func show(_ geometry: SimulatorScreenGeometry) {
        guard geometry != self.geometry else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.bounds = CGRect(origin: .zero, size: geometry.size)
        surfaceLayer.cornerRadius = geometry.cornerRadius
        surfaceLayer.setAffineTransform(CGAffineTransform(rotationAngle: geometry.turns * .pi / 2))
        CATransaction.commit()
        self.geometry = geometry
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    /// Only the screen takes the mouse; around it, clicks go to what is
    /// behind.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let point = screenPoint(convert(point, from: superview)) else {
            return nil
        }
        let size = shownSurface.bounds.size
        return CGRect(origin: .zero, size: size).contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A drag on the screen is a finger's, never the window's.
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        guard let location = location(of: event) else {
            return
        }
        let started = ScreenTouch.edge(startingAt: location, quarterTurns: geometry?.quarterTurns ?? 0)
        edge = started
        link.touch(.began, at: location, from: started)
        showDot(at: location)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let edge, let location = location(of: event) else {
            return
        }
        link.touch(.moved, at: location, from: edge)
        showDot(at: location)
    }

    override func mouseUp(with event: NSEvent) {
        guard let edge else {
            return
        }
        if let location = location(of: event) {
            link.touch(.ended, at: location, from: edge)
        }
        self.edge = nil
        showDot(at: nil)
    }

    /// The screen as it is drawn this moment, part way through a turn too.
    private var shownSurface: CALayer {
        surfaceLayer.presentation() ?? surfaceLayer
    }

    /// A point in the view as a point on the upright screen, in its points.
    private func screenPoint(_ point: CGPoint) -> CGPoint? {
        guard let layer else {
            return nil
        }
        return shownSurface.convert(point, from: layer)
    }

    /// Where the event is on the device's upright screen, as fractions of it.
    private func location(of event: NSEvent) -> CGPoint? {
        screenPoint(convert(event.locationInWindow, from: nil)).map {
            ScreenTouch.location(of: $0, in: shownSurface.bounds.size)
        }
    }

    /// Draws the dot at a location on the screen, or takes it away.
    ///
    /// It is drawn on the screen's layer, so it turns with the screen.
    private func showDot(at location: CGPoint?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let location {
            if dot.superlayer !== surfaceLayer {
                dot.fillColor = NSColor.gray.withAlphaComponent(0.55).cgColor
                dot.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor
                surfaceLayer.addSublayer(dot)
            }
            // About a finger's width: a ninth of an iPhone's screen, half that
            // of an iPad's.
            let size = surfaceLayer.bounds.size
            let diameter = size.width * (geometry?.family == .tablet ? 0.055 : 0.11)
            dot.lineWidth = diameter * 0.05
            dot.path = CGPath(
                ellipseIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)
                    .insetBy(dx: dot.lineWidth / 2, dy: dot.lineWidth / 2),
                transform: nil
            )
            dot.frame = CGRect(
                x: location.x * size.width - diameter / 2,
                y: location.y * size.height - diameter / 2,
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
