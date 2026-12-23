import SimulatorBridge
import SwiftUI

/// A simulator while it is connected: its screens, live, and what is done to
/// it, touching, turning and folding it.
///
/// It is made when a simulator is connected and gone when it is disconnected,
/// as a `Talk` is when a talk starts and ends, so nothing of one connection
/// is left for the next.
///
/// Its touch screen is connected apart from its screens: just after the
/// device boots, it may take touches only some seconds later. Until it does,
/// every look at the running simulators tries again.
@Observable
@MainActor
final class ConnectedSimulator {
    let device: SimulatorDevice

    /// The main screen: the only one, or the inner one of a device that
    /// folds.
    let inner: SimulatorDisplay

    /// The outer screen of a device that folds, such as an iPhone Duo, which
    /// it lights once closed.
    let cover: SimulatorDisplay?

    /// How a device that folds is folded, or `nil` for one that does not.
    private(set) var fold: SimulatorFold?

    /// Which way up the device is held, once it has said.
    private(set) var orientation: SimulatorScreenOrientation?

    @ObservationIgnored private let pose: SDXSimulatorPose?

    @ObservationIgnored private let reader: SDXSimulatorOrientationReader?

    /// The touch screen, once it takes touches.
    @ObservationIgnored private var digitizer: SDXSimulatorDigitizer?

    /// Whether the touch screen is being connected to, so it is not twice.
    @ObservationIgnored private var isConnectingDigitizer = false

    @ObservationIgnored private var isStopped = false

    init(_ device: SimulatorDevice, parts: SimulatorParts) {
        self.device = device
        pose = parts.pose
        reader = parts.reader
        inner = SimulatorDisplay(parts.inner)
        if let cover = parts.cover {
            self.cover = SimulatorDisplay(cover)
            fold = SimulatorFold()
        }
        else {
            cover = nil
        }
        for display in [inner, cover].compactMap(\.self) {
            display.start { [weak self] in self?.readOrientation() }
        }
        pose?.start(
            on: .main,
            litScreenChanged: { [weak self] displayID in
                MainActor.assumeIsolated {
                    self?.lit(displayID)
                }
            },
            orientationChanged: { [weak self] orientation in
                MainActor.assumeIsolated {
                    self?.held(orientation)
                }
            }
        )
        readOrientation()
    }

    /// Lets go of the simulator, for good.
    func stop() {
        isStopped = true
        inner.stop()
        cover?.stop()
        pose?.stop()
        reader?.stop()
        digitizer?.cancel()
        digitizer = nil
    }

    // MARK: Touching

    /// Connects to the touch screen, unless it is connected already.
    ///
    /// A simulator that takes no touches yet is left to the next try.
    func connectDigitizer() async {
        if isStopped || isConnectingDigitizer || digitizer?.isConnected == true {
            return
        }
        digitizer = nil
        isConnectingDigitizer = true
        let udid = device.id
        let connected = await SimulatorQueue.run {
            try? SDXSimulatorDigitizer(deviceUDID: udid)
        }
        isConnectingDigitizer = false
        // It may have been let go of while this was connecting.
        guard !isStopped else {
            connected?.cancel()
            return
        }
        digitizer = connected
    }

    /// Passes one moment of a touch on to the simulator, at a point on its
    /// screen given as fractions of its width and height from the top left:
    /// on the outer screen of a device that folds, if `onCover`.
    ///
    /// A touch that comes before the simulator takes touches is dropped.
    func touch(
        _ phase: SimulatorTouchPhase,
        at location: CGPoint,
        from edge: SimulatorScreenEdge = .none,
        onCover: Bool = false
    ) {
        guard let digitizer, digitizer.isConnected else {
            return
        }
        // A device with one screen takes its touches with no screen named.
        let displayID = cover.map { (onCover ? $0 : inner).displayID } ?? 0
        digitizer.sendTouch(at: location, phase: phase, edge: edge, displayID: displayID)
    }

    /// Presses the Home button and lets go of it: the simulator goes home,
    /// as a swipe up from its bottom edge does.
    func pressHome() {
        guard let digitizer, digitizer.isConnected else {
            return
        }
        digitizer.sendHomeButton(isDown: true)
        Task {
            // Held as briefly as a finger would.
            try? await Task.sleep(for: .milliseconds(80))
            digitizer.sendHomeButton(isDown: false)
        }
    }

    // MARK: Turning

    /// The quarter turns, clockwise, the device is drawn turned.
    ///
    /// They are those of the way up it is held, not its interface: an app
    /// that keeps upright is turned with the device, as it is in the hand.
    /// A device that folds is held upright with its outer screen upright,
    /// which stands turned on the device as it is drawn.
    var quarterTurns: Int {
        guard cover == nil else {
            return (orientation ?? .portrait).quarterTurns - DeviceLayers.coverTurns
        }
        return (orientation ?? inner.orientation).quarterTurns
    }

    /// The quarter turns, clockwise, the surface of the screen touched is
    /// turned to stand its interface upright: of the outer screen, if
    /// `onCover`.
    func interfaceTurns(onCover: Bool) -> Int {
        guard let cover else {
            return inner.orientation.quarterTurns
        }
        // On the inner screen of a device that folds, every app turns with
        // the device, and the screen does not say which way its interface is.
        return onCover ? cover.orientation.quarterTurns : quarterTurns
    }

    /// Turns the simulator a quarter turn clockwise, as turning it in the
    /// hand would.
    ///
    /// The interface may not follow: an app that keeps upright stays so.
    func turnClockwise() {
        if let pose {
            // It tells when it has turned.
            pose.turn(to: (orientation ?? .portrait).turnedClockwise)
            return
        }
        let turned = (orientation ?? inner.orientation).turnedClockwise
        inner.turn(to: turned)
        guard reader != nil else {
            return
        }
        // The device does not say when it has turned, so it is asked until
        // it has, for a moment.
        Task {
            for _ in 0..<10 where orientation != turned {
                try? await Task.sleep(for: .milliseconds(40))
                readOrientation()
            }
        }
    }

    /// Reads which way up the device is held, if it does not tell by itself,
    /// and its interface is drawn.
    func readOrientation() {
        guard !isStopped else {
            return
        }
        reader?.read(on: .main) { [weak self] orientation in
            MainActor.assumeIsolated {
                self?.held(orientation)
            }
        }
        (cover ?? inner).readOrientation()
    }

    /// Hears which way up the device is held.
    private func held(_ orientation: SimulatorScreenOrientation) {
        if self.orientation != orientation {
            self.orientation = orientation
        }
    }

    // MARK: Folding

    /// Opens a device that folds to the given angle, in degrees: 0 closed,
    /// 180 flat open.
    func open(to degrees: Double) {
        guard let pose, var fold else {
            return
        }
        fold.open(to: degrees)
        self.fold = fold
        pose.open(to: fold.hinge)
    }

    /// Hears which screen a device that folds has lit.
    private func lit(_ displayID: UInt) {
        fold?.lit(displayID == cover?.displayID ? .cover : .inner)
    }
}

/// What a simulator is reached through: its screens, and what tells how it
/// is held.
///
/// Finding them blocks, so it is done on `SimulatorQueue`.
struct SimulatorParts: @unchecked Sendable {
    let inner: SDXSimulatorScreen
    let cover: SDXSimulatorScreen?
    let pose: SDXSimulatorPose?
    let reader: SDXSimulatorOrientationReader?

    init(of device: SimulatorDevice) throws {
        let screens = try SDXSimulatorScreen.screens(ofDeviceUDID: device.id)
        inner = screens[screens.count - 1]
        // A device with two screens folds, and has a hinge.
        cover = screens.count > 1 ? screens[0] : nil
        pose = cover == nil ? nil : try? SDXSimulatorPose(deviceUDID: device.id)
        reader = cover == nil ? try? SDXSimulatorOrientationReader(deviceUDID: device.id) : nil
    }
}
