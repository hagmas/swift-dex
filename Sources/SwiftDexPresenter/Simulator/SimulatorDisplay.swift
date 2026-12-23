import IOSurface
import QuartzCore
import SimulatorBridge
import SwiftUI

/// One screen of a connected simulator, live in the layers showing it.
@Observable
@MainActor
final class SimulatorDisplay {
    /// The surface the device draws the screen into, while it has one.
    private(set) var surface: IOSurfaceRef?

    /// The radius of the screen's corners, as a fraction of its width:
    /// measured from the surface whenever it changes.
    private(set) var cornerRadiusFraction: CGFloat = 0

    /// Which way up the interface is drawn in the surface, as last read.
    private(set) var orientation: SimulatorScreenOrientation

    @ObservationIgnored private let screen: SDXSimulatorScreen

    /// The layers showing the screen, told when the device draws into it.
    @ObservationIgnored private let layers = NSHashTable<CALayer>.weakObjects()

    /// The screen, its interface taken to be drawn the given way up until it
    /// is read.
    init(_ screen: SDXSimulatorScreen, orientation: SimulatorScreenOrientation) {
        self.screen = screen
        self.orientation = orientation
        setSurface(screen.surface)
    }

    /// The screen's number among the device's displays.
    var displayID: UInt { screen.displayID }

    /// The screen's size in pixels, as it stands upright, while it has a
    /// surface.
    var size: CGSize? {
        surface.map { CGSize(width: IOSurfaceGetWidth($0), height: IOSurfaceGetHeight($0)) }
    }

    /// Listens for the device to draw into the screen, and calls
    /// `orientationChanged` when its interface may have turned.
    func start(orientationChanged: @escaping @MainActor () -> Void) {
        screen.start(
            on: .main,
            surfaceChanged: { [weak self] surface in
                // Told on the main queue, and kept there: IOSurfaceRef is not
                // Sendable, but this one never leaves the main thread.
                nonisolated(unsafe) let surface = surface
                MainActor.assumeIsolated {
                    self?.setSurface(surface)
                }
            },
            damaged: { [weak self] in
                MainActor.assumeIsolated {
                    self?.drawAgain()
                }
            },
            orientationChanged: {
                MainActor.assumeIsolated {
                    orientationChanged()
                }
            }
        )
    }

    /// Stops listening.
    func stop() {
        screen.stop()
    }

    /// Shows the screen in the given layer, drawn again whenever the device
    /// draws.
    func addLayer(_ layer: CALayer) {
        layers.add(layer)
        layer.contents = surface
    }

    /// Reads which way up the interface is drawn now.
    func readOrientation() {
        orientation = screen.orientation
    }

    /// Turns the device, all of it, so that its interface is drawn the given
    /// way up.
    func turn(to orientation: SimulatorScreenOrientation) {
        try? screen.turn(to: orientation)
    }

    private func setSurface(_ surface: IOSurfaceRef?) {
        self.surface = surface
        cornerRadiusFraction = surface.map(cornerRadiusFraction(of:)) ?? 0
        for layer in layers.allObjects {
            layer.contents = surface
        }
    }

    /// Tells every layer showing the screen that the surface has new pixels.
    ///
    /// The surface is the same object, so setting it as the contents again
    /// would do nothing: the layer has to be told it changed.
    private func drawAgain() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in layers.allObjects {
            layer.setContentsChanged()
        }
        CATransaction.commit()
    }
}

extension CALayer {
    /// Tells the layer its contents, an IOSurface, has been drawn into.
    ///
    /// Core Animation's own way of saying so, which it does not publish.
    fileprivate func setContentsChanged() {
        let selector = NSSelectorFromString("setContentsChanged")
        if responds(to: selector) {
            perform(selector)
        }
    }
}

extension SimulatorScreenOrientation {
    /// The way up after a quarter turn of the device counterclockwise.
    var turnedCounterclockwise: SimulatorScreenOrientation {
        switch self {
        case .portrait: .landscapeLeft
        case .landscapeLeft: .portraitUpsideDown
        case .portraitUpsideDown: .landscapeRight
        case .landscapeRight: .portrait
        @unknown default: .portrait
        }
    }

    /// How many quarter turns, clockwise, the surface is turned to be shown
    /// with its interface upright: the turns of the device itself.
    var quarterTurns: Int {
        switch self {
        case .portrait: 0
        case .landscapeRight: 1
        case .portraitUpsideDown: 2
        case .landscapeLeft: 3
        @unknown default: 0
        }
    }
}
