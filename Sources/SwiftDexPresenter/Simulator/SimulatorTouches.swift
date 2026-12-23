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
    /// upright screen starts from, when the screen has to be turned the given
    /// quarter turns clockwise to stand its interface upright: the edge at
    /// the interface's bottom, wherever that is shown.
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

    /// An edge of the interface, whose screen is turned the given quarter
    /// turns clockwise to stand it upright, as the edge of the device's
    /// upright screen.
    static func upright(_ edge: SimulatorScreenEdge, quarterTurns: Int) -> SimulatorScreenEdge {
        // The edges clockwise from the top, as the surface has them.
        let clockwise: [SimulatorScreenEdge] = [.top, .right, .bottom, .left]
        guard let index = clockwise.firstIndex(of: edge) else {
            return edge
        }
        return clockwise[(((index - quarterTurns) % 4) + 4) % 4]
    }
}

/// The view the device is drawn in, with its screen live, which passes the
/// mouse on the screen on as a finger, and shows where the finger is, for the
/// audience to see, as the Simulator app shows touches.
///
/// The view covers all the space the device is drawn in, and the device is
/// layers in its middle, turned as one. So the view itself is never moved or
/// turned, and a click is found on the screen as it is drawn at that moment,
/// even while it turns.
///
/// The mouse is read here, in AppKit, rather than with a SwiftUI gesture,
/// because a gesture misses the click that brings its window to the front:
/// in a talk the console window is often in front, and the first touch on
/// the device would be lost.
final class SimulatorDeviceLayerView: NSView {
    /// The simulator touched, if one is connected.
    private let simulator: ConnectedSimulator?

    /// The device, in layers.
    let device = DeviceLayers()

    /// How the device is drawn now.
    private var geometry: SimulatorDeviceGeometry?

    /// The screen the touch going on is on, and the edge it started from,
    /// while one is.
    private var touching: (screen: CALayer, isCover: Bool, edge: SimulatorScreenEdge)?

    /// Where the finger is, drawn over the screen while it is down.
    private let dot = CAShapeLayer()

    init(simulator: ConnectedSimulator?) {
        self.simulator = simulator
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(device.layer)
        for screen in device.innerScreens {
            simulator?.inner.addLayer(screen)
        }
        simulator?.cover?.addLayer(device.cover)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }

    /// Draws the device as the geometry says, at once: a turn or a fold is
    /// animated by being given one geometry after another.
    func show(_ geometry: SimulatorDeviceGeometry) {
        guard geometry != self.geometry else {
            return
        }
        device.lay(geometry.frame, screenWidth: geometry.screenWidth, turns: geometry.turns, hinge: geometry.hinge)
        self.geometry = geometry
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        device.layer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    /// Only a screen takes the mouse; around it, clicks go to what is behind.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let layer, device.screen(at: convert(point, from: superview), from: layer) != nil else {
            return nil
        }
        return self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A drag on the screen is a finger's, never the window's.
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        guard let layer, let touched = device.screen(at: point(of: event), from: layer) else {
            return
        }
        let edge = ScreenTouch.edge(
            startingAt: touched.location,
            quarterTurns: simulator?.interfaceTurns(onCover: touched.isCover) ?? 0
        )
        touching = (touched.layer, touched.isCover, edge)
        simulator?.touch(.began, at: touched.location, from: edge, onCover: touched.isCover)
        showDot(at: touched)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let layer, let touching else {
            return
        }
        let touched = device.screenPoint(point(of: event), from: layer, on: touching.screen)
        simulator?.touch(.moved, at: touched.location, from: touching.edge, onCover: touching.isCover)
        showDot(at: touched)
    }

    override func mouseUp(with event: NSEvent) {
        guard let layer, let touching else {
            return
        }
        let touched = device.screenPoint(point(of: event), from: layer, on: touching.screen)
        simulator?.touch(.ended, at: touched.location, from: touching.edge, onCover: touching.isCover)
        self.touching = nil
        showDot(at: nil)
    }

    /// Where the event is, in the view.
    private func point(of event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    /// Draws the dot where a finger is on a screen, or takes it away.
    ///
    /// It is drawn on the screen's layer, so it turns and folds with it.
    private func showDot(at touched: ScreenPoint?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let touched {
            if dot.superlayer !== touched.layer {
                dot.fillColor = NSColor.gray.withAlphaComponent(0.55).cgColor
                dot.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor
                dot.isDoubleSided = false
                touched.layer.addSublayer(dot)
            }
            // About a finger's width: a ninth of an iPhone's screen, half that
            // of an iPad's.
            let width = touched.layer.bounds.width
            let diameter = width * (geometry?.frame.family == .tablet ? 0.055 : 0.11)
            dot.lineWidth = diameter * 0.05
            dot.path = CGPath(
                ellipseIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)
                    .insetBy(dx: dot.lineWidth / 2, dy: dot.lineWidth / 2),
                transform: nil
            )
            dot.frame = CGRect(
                x: touched.point.x - diameter / 2,
                y: touched.point.y - diameter / 2,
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
