import Foundation
import SimulatorBridge
import SwiftUI

/// Which simulators are running, and the one connected to show in a talk.
///
/// It is connected while the deck is previewed, so the talk has it from its
/// first slide, and it stays connected until it is disconnected or the device
/// stops. What is done with it while it is connected is
/// `ConnectedSimulator`'s.
@Observable
@MainActor
final class SimulatorLink {
    /// The simulators that are running, as last looked at.
    private(set) var devices: [SimulatorDevice] = []

    /// The simulator chosen to be connected, if one is: `connected` once it
    /// has been connected to, in a moment.
    ///
    /// Set by `connect(_:)` and `disconnect()`, and by tests, to stand for a
    /// simulator connected without one running.
    var device: SimulatorDevice?

    /// The simulator connected, once it is.
    private(set) var connected: ConnectedSimulator?

    /// Why the last look or connection failed, if it did.
    private(set) var problem: String?

    /// Looks again at which simulators are running, and lets go of the one
    /// connected if it has stopped.
    func refresh() async {
        let looked = await SimulatorQueue.run {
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
                    // It may have been turned from elsewhere.
                    connected?.readOrientation()
                    await connected?.connectDigitizer()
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
        let found = await SimulatorQueue.run {
            Result { try SimulatorParts(of: device) }
        }
        // Another may have been asked for while this one was connecting.
        guard self.device == device else {
            if case .success(let parts) = found {
                parts.hinge?.stop()
            }
            return
        }
        switch found {
        case .success(let parts):
            connected?.stop()
            let simulator = ConnectedSimulator(device, parts: parts)
            connected = simulator
            problem = nil
            await simulator.connectDigitizer()
        case .failure(let error):
            self.device = nil
            problem = error.localizedDescription
        }
    }

    /// Lets go of the simulator connected.
    func disconnect() {
        connected?.stop()
        connected = nil
        device = nil
    }
}

/// The queue simulators are looked for and connected to on.
///
/// Both wait on CoreSimulator's service, up to a tenth of a second the first
/// time. Everything else, the surface a screen is drawn into included, is
/// quick enough for the main thread.
enum SimulatorQueue {
    private static let queue = DispatchQueue(label: "SwiftDexPresenter.simulator")

    static func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: work())
            }
        }
    }
}
