import Foundation
import SimulatorBridge
import SwiftDexDevice
import SwiftDexPresenter
import SwiftUI

extension DemoSource where Self == SimulatorSource {
    /// The simulators that are running on this Mac.
    public static var simulators: SimulatorSource { SimulatorSource() }
}

/// The simulators that are running on this Mac, each a demo to show in a
/// talk.
///
/// ```swift
/// DeckScenes(deck: MyDeck(), demos: [.simulators])
/// ```
///
/// It needs Xcode, and reaches the simulators through Xcode's private
/// frameworks, as Xcode's Simulator app does.
@Observable
@MainActor
public final class SimulatorSource: DemoSource {
    /// What the menu they are added from calls them.
    public let name = "Simulator"

    /// The symbol that stands for them in that menu.
    public let systemImage = "apple.logo"

    /// The simulators that are running, as last looked at.
    private(set) var simulators: [SimulatorDemo] = []

    /// Why the last look found none, if it did not.
    public private(set) var problem: String?

    /// The simulators that are running, as demos.
    public var demos: [any Demo] { simulators }

    /// Knows of no simulator until it is asked to look.
    public init() {}

    /// Looks again at which simulators are running.
    public func refresh() async {
        let looked = await SimulatorQueue.run {
            Result { try SDXSimulatorDevice.bootedDevices().map(SimulatorDevice.init) }
        }
        switch looked {
        case .success(let running):
            found(running)
            for simulator in simulators {
                await simulator.refresh()
            }
        case .failure(let error):
            // The one in use may well be running still.
            simulators.removeAll { !$0.isInUse }
            problem = error.localizedDescription
        }
    }

    /// Takes the simulators found running, keeping those known already.
    func found(_ running: [SimulatorDevice]) {
        let now = running.map { device in
            simulators.first { $0.device == device } ?? SimulatorDemo(device)
        }
        // Seen to change only when it does.
        if now.map(\.id) != simulators.map(\.id) || !zip(now, simulators).allSatisfy({ $0 === $1 }) {
            simulators = now
        }
        problem = running.isEmpty ? "No simulator is running" : nil
    }
}

/// A simulator that is running, shown in a talk in the device drawn around
/// it.
///
/// What is done with it while it is connected is `ConnectedSimulator`'s.
@Observable
@MainActor
final class SimulatorDemo: Demo {
    let device: SimulatorDevice

    /// The simulator while it is connected, once it is.
    private(set) var connected: ConnectedSimulator?

    /// The connecting going on, if any, told from one given up before it.
    private var connecting: UUID?

    init(_ device: SimulatorDevice) {
        self.device = device
    }

    var id: String { device.id }

    var name: String { device.name }

    var detail: String? { device.runtimeName }

    let systemImage = "apple.logo"

    /// Whether it is connected, or being connected to.
    var isInUse: Bool {
        connected != nil || connecting != nil
    }

    func connect() async throws {
        disconnect()
        let connecting = UUID()
        self.connecting = connecting
        let device = device
        let found = await SimulatorQueue.run {
            Result { try SimulatorParts(of: device) }
        }
        // It may have been let go of while it was connecting.
        guard self.connecting == connecting else {
            if case .success(let parts) = found {
                parts.pose?.stop()
            }
            return
        }
        self.connecting = nil
        let simulator = ConnectedSimulator(device, parts: try found.get())
        connected = simulator
        await simulator.connectDigitizer()
    }

    func disconnect() {
        connecting = nil
        connected?.stop()
        connected = nil
    }

    /// Looks again at how the device is, while it is connected.
    func refresh() async {
        // It may have been turned from elsewhere.
        connected?.readOrientation()
        await connected?.connectDigitizer()
    }

    var body: some View {
        DeviceView(connected, isConnecting: isInUse, kind: "simulator")
            // Made again for another connection, since its layers are its
            // simulator's for good.
            .id(connected.map(ObjectIdentifier.init))
    }

    var controls: some View {
        DeviceControls(connected, kind: "simulator")
    }
}

/// The queue simulators are looked for and connected to on.
///
/// Both wait on CoreSimulator's service, up to a tenth of a second the first
/// time. Everything else, the surface a screen is drawn into included, is
/// quick enough for the main thread.
enum SimulatorQueue {
    private static let queue = DispatchQueue(label: "SwiftDexSimulator")

    static func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: work())
            }
        }
    }
}
