import IOSurface
import QuartzCore
import SimulatorBridge
import SwiftUI

/// A running simulator, connected to show in a talk.
///
/// It is connected while the deck is previewed, so the talk has it from its
/// first slide, and it stays connected until it is disconnected or the device
/// stops. It shows the device's screen live, and passes touches on to it.
///
/// Its touch screen is connected apart from its screen: just after the
/// device boots, it may take touches only some seconds later. Until it does,
/// every look at the running simulators tries again.
///
/// Looking for the running simulators and connecting to one are done on a
/// queue of its own: they wait on CoreSimulator's service, up to a tenth of a
/// second the first time. Everything else, the surface the screen is drawn
/// into included, is quick enough for the main thread.
@Observable
@MainActor
final class SimulatorLink {
    /// The simulators that are running, as last looked at.
    private(set) var devices: [SimulatorDevice] = []

    /// The simulator connected, if one is.
    ///
    /// Set by `connect(_:)` and `disconnect()`, and by tests, to stand for a
    /// simulator connected without one running.
    var device: SimulatorDevice?

    /// The surface the simulator connected draws its screen into, while it
    /// has one to show.
    private(set) var surface: IOSurfaceRef?

    /// The radius of the screen's corners, as a fraction of its width:
    /// measured from the surface whenever it changes.
    private(set) var cornerRadiusFraction: CGFloat = 0

    /// Which way up the simulator's interface is drawn in its surface.
    private(set) var orientation: SimulatorScreenOrientation = .portrait

    /// Why the last look or connection failed, if it did.
    private(set) var problem: String?

    /// The screen of the simulator connected, through which its surface and
    /// its drawing are reached.
    @ObservationIgnored private var simulatorScreen: SDXSimulatorScreen?

    /// The touch screen of the simulator connected, once it takes touches.
    @ObservationIgnored private var digitizer: SDXSimulatorDigitizer?

    /// Whether the touch screen is being connected to, so it is not twice.
    @ObservationIgnored private var isConnectingDigitizer = false

    /// The layers showing the screen, told when the device draws into it.
    @ObservationIgnored private let layers = NSHashTable<CALayer>.weakObjects()

    @ObservationIgnored private let queue = DispatchQueue(label: "SwiftDexPresenter.simulator")

    /// Looks again at which simulators are running, and lets go of the one
    /// connected if it has stopped.
    func refresh() async {
        let looked = await onQueue {
            Result { try SDXSimulatorDevice.bootedDevices().map(SimulatorDevice.init) }
        }
        switch looked {
        case .success(let running):
            devices = running
            if problem != nil, device == nil {
                problem = nil
            }
            if let device {
                if running.contains(device) {
                    await connectDigitizer(device)
                }
                else {
                    disconnect()
                }
            }
        case .failure(let error):
            devices = []
            problem = error.localizedDescription
        }
    }

    /// Looks at which simulators are running every few seconds, for as long
    /// as the task that calls it runs.
    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(3))
        }
    }

    /// Connects to the given simulator, letting go of any other.
    func connect(_ device: SimulatorDevice) async {
        disconnect()
        self.device = device
        let connected = await onQueue {
            Result { try SDXSimulatorScreen(deviceUDID: device.id) }
        }
        // Another may have been asked for while this one was connecting.
        guard self.device == device else {
            return
        }
        switch connected {
        case .success(let simulatorScreen):
            self.simulatorScreen = simulatorScreen
            show(simulatorScreen)
            problem = nil
            await connectDigitizer(device)
        case .failure(let error):
            self.device = nil
            problem = error.localizedDescription
        }
    }

    /// Connects to the touch screen of the simulator connected, unless it is
    /// connected already.
    ///
    /// A simulator that takes no touches yet is left to the next try.
    private func connectDigitizer(_ device: SimulatorDevice) async {
        if digitizer?.isConnected == true || isConnectingDigitizer {
            return
        }
        digitizer = nil
        isConnectingDigitizer = true
        let connected = await onQueue {
            try? SDXSimulatorDigitizer(deviceUDID: device.id)
        }
        isConnectingDigitizer = false
        guard self.device == device else {
            connected?.cancel()
            return
        }
        digitizer = connected
    }

    /// Passes one moment of a touch on to the simulator, at a point on its
    /// screen given as fractions of its width and height from the top left.
    ///
    /// A touch that comes before the simulator takes touches is dropped.
    func touch(_ phase: SimulatorTouchPhase, at location: CGPoint, from edge: SimulatorScreenEdge = .none) {
        guard let digitizer, digitizer.isConnected else {
            return
        }
        digitizer.sendTouch(at: location, phase: phase, edge: edge)
    }

    /// Lets go of the simulator connected.
    func disconnect() {
        simulatorScreen?.stop()
        simulatorScreen = nil
        orientation = .portrait
        digitizer?.cancel()
        digitizer = nil
        device = nil
        setSurface(nil)
    }

    /// Turns the simulator a quarter turn counterclockwise from the way its
    /// interface is drawn, as turning it in the hand would.
    ///
    /// The interface may not follow: an app that keeps upright stays so, and
    /// the device turns nothing while its app switcher is open. A turn after
    /// such a one goes on from the interface again, not from the turn it did
    /// not follow.
    func turnCounterclockwise() {
        try? simulatorScreen?.turn(to: orientation.turnedCounterclockwise)
    }

    /// Shows the screen in the given layer, drawn again whenever the device
    /// draws.
    func addLayer(_ layer: CALayer) {
        layers.add(layer)
        layer.contents = surface
    }

    /// Takes the screen's surface and listens for the device to draw.
    private func show(_ simulatorScreen: SDXSimulatorScreen) {
        setSurface(simulatorScreen.surface)
        orientation = simulatorScreen.orientation
        simulatorScreen.start(
            on: .main,
            surfaceChanged: { [weak self] surface in
                // Told on the main queue, and kept there: IOSurfaceRef is not
                // Sendable, but this one never leaves the main thread.
                nonisolated(unsafe) let surface = surface
                MainActor.assumeIsolated {
                    // Unless another simulator has been connected since.
                    guard let self, self.simulatorScreen === simulatorScreen else {
                        return
                    }
                    self.setSurface(surface)
                }
            },
            damaged: { [weak self] in
                MainActor.assumeIsolated {
                    self?.drawAgain()
                }
            },
            orientationChanged: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.simulatorScreen === simulatorScreen else {
                        return
                    }
                    self.orientation = simulatorScreen.orientation
                }
            }
        )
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

    private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: work())
            }
        }
    }
}

/// A simulator that is running.
struct SimulatorDevice: Identifiable, Hashable, Sendable {
    /// The device's identifier, as `simctl` lists it.
    let id: String

    /// The name it was given, such as "iPhone 18 Pro".
    let name: String

    /// The system it runs, such as "iOS 27.3".
    let runtimeName: String

    /// Whether it is an iPhone or an iPad.
    let family: SimulatorDeviceFamily

    init(_ device: SDXSimulatorDevice) {
        id = device.udid
        name = device.name
        runtimeName = device.runtimeName
        family = device.family
    }

    init(id: String, name: String, runtimeName: String, family: SimulatorDeviceFamily = .phone) {
        self.id = id
        self.name = name
        self.runtimeName = runtimeName
        self.family = family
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
