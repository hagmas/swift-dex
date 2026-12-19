import IOSurface
import QuartzCore
import SimulatorBridge
import SwiftUI

/// A running simulator, connected to show in a talk.
///
/// It is connected while the deck is previewed, so the talk has it from its
/// first slide, and it stays connected until it is disconnected or the device
/// stops. It shows the device's screen live; touching it comes later.
///
/// Every call into CoreSimulator is made on a queue of its own, never the
/// main thread: CoreSimulator answers on the main queue, and would wait on
/// itself.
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

    /// The screen of the simulator connected, while it has one to show.
    private(set) var screen: SimulatorScreenImage?

    /// Why the last look or connection failed, if it did.
    private(set) var problem: String?

    @ObservationIgnored private var connection: SDXSimulatorScreen?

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
            if let device, !running.contains(device) {
                disconnect()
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
        case .success(let connection):
            self.connection = connection
            await show(connection)
            problem = nil
        case .failure(let error):
            self.device = nil
            problem = error.localizedDescription
        }
    }

    /// Lets go of the simulator connected.
    func disconnect() {
        if let connection {
            queue.async {
                connection.stop()
            }
        }
        connection = nil
        device = nil
        screen = nil
    }

    /// Shows the screen in the given layer, drawn again whenever the device
    /// draws.
    func addLayer(_ layer: CALayer) {
        layers.add(layer)
        layer.contents = screen?.surface
    }

    /// Takes the screen's surface and listens for the device to draw.
    private func show(_ connection: SDXSimulatorScreen) async {
        let image = await onQueue {
            connection.surface.map { SimulatorScreenImage(surface: $0, cornerRadiusFraction: connection.cornerRadiusFraction) }
        }
        setScreen(image)
        queue.async { [weak self] in
            connection.start(
                on: .main,
                surfaceChanged: { surface in
                    let image = surface.map {
                        SimulatorScreenImage(surface: $0, cornerRadiusFraction: connection.cornerRadiusFraction)
                    }
                    MainActor.assumeIsolated {
                        guard let self, self.connection === connection else {
                            return
                        }
                        self.setScreen(image)
                    }
                },
                damaged: {
                    MainActor.assumeIsolated {
                        self?.drawAgain()
                    }
                }
            )
        }
    }

    private func setScreen(_ image: SimulatorScreenImage?) {
        screen = image
        for layer in layers.allObjects {
            layer.contents = image?.surface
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

    init(_ device: SDXSimulatorDevice) {
        id = device.udid
        name = device.name
        runtimeName = device.runtimeName
    }

    init(id: String, name: String, runtimeName: String) {
        self.id = id
        self.name = name
        self.runtimeName = runtimeName
    }
}

/// A simulator's screen, as the surface it draws into.
struct SimulatorScreenImage: @unchecked Sendable {
    /// The screen, its corners clear where the device's are rounded.
    let surface: IOSurfaceRef

    /// The radius of its corners, as a fraction of its width.
    let cornerRadiusFraction: CGFloat

    /// Its size in pixels.
    var pixelSize: CGSize {
        CGSize(width: IOSurfaceGetWidth(surface), height: IOSurfaceGetHeight(surface))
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
