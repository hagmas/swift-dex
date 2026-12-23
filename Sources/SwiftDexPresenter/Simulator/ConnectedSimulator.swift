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

    /// Which way up the device is held, once it has said, or `nil` for a
    /// device that folds, which goes by its screens' interfaces.
    private(set) var orientation: SimulatorScreenOrientation?

    @ObservationIgnored private let hinge: SDXSimulatorHinge?

    @ObservationIgnored private let reader: SDXSimulatorOrientationReader?

    /// The touch screen, once it takes touches.
    @ObservationIgnored private var digitizer: SDXSimulatorDigitizer?

    /// Whether the touch screen is being connected to, so it is not twice.
    @ObservationIgnored private var isConnectingDigitizer = false

    @ObservationIgnored private var isStopped = false

    init(_ device: SimulatorDevice, parts: SimulatorParts) {
        self.device = device
        hinge = parts.hinge
        reader = parts.reader
        if let cover = parts.cover {
            // Until the device says which screen it lit, each is taken as it
            // is usually held: the inner one sideways, the outer upright.
            inner = SimulatorDisplay(parts.inner, orientation: .landscapeRight)
            self.cover = SimulatorDisplay(cover, orientation: .portrait)
            fold = SimulatorFold()
        }
        else {
            inner = SimulatorDisplay(parts.inner, orientation: .portrait)
            cover = nil
        }
        for display in [inner, cover].compactMap(\.self) {
            display.start { [weak self] in self?.readOrientation() }
        }
        hinge?.start(on: .main) { [weak self] displayID in
            MainActor.assumeIsolated {
                self?.lit(displayID)
            }
        }
        readOrientation()
    }

    /// Lets go of the simulator, for good.
    func stop() {
        isStopped = true
        inner.stop()
        cover?.stop()
        hinge?.stop()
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

    // MARK: Turning

    /// The quarter turns, clockwise, the device is turned.
    ///
    /// They are those of the way up it is held, not its interface: an app
    /// that keeps upright is turned with the device, as it is in the hand.
    /// A device that folds goes by the interface of the screen it is used by,
    /// the outer one's less the turn it stands at on the device.
    var quarterTurns: Int {
        if let cover, fold?.usesCover == true {
            return cover.orientation.quarterTurns - DeviceLayers.coverTurns
        }
        return (orientation ?? inner.orientation).quarterTurns
    }

    /// The quarter turns, clockwise, the surface of the screen touched is
    /// turned to stand its interface upright: of the outer screen, if
    /// `onCover`.
    func interfaceTurns(onCover: Bool) -> Int {
        (onCover ? cover ?? inner : inner).orientation.quarterTurns
    }

    /// Turns the simulator a quarter turn clockwise, as turning it in the
    /// hand would.
    ///
    /// The interface may not follow: an app that keeps upright stays so.
    func turnClockwise() {
        // A device that folds is turned from the way its lit screen's
        // interface is drawn.
        let lit = fold?.isCoverLit == true ? cover ?? inner : inner
        let turned = (orientation ?? lit.orientation).turnedClockwise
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

    /// Reads which way up the device is held, and its interface is drawn, on
    /// the screen it may be read from now.
    func readOrientation() {
        guard !isStopped else {
            return
        }
        reader?.read(on: .main) { [weak self] orientation in
            MainActor.assumeIsolated {
                guard let self, self.orientation != orientation else {
                    return
                }
                self.orientation = orientation
            }
        }
        guard let fold else {
            inner.readOrientation()
            return
        }
        switch fold.settledScreen {
        case .inner: inner.readOrientation()
        case .cover: cover?.readOrientation()
        case nil: break
        }
    }

    // MARK: Folding

    /// Opens a device that folds to the given angle, in degrees: 0 closed,
    /// 180 flat open.
    func open(to degrees: Double) {
        guard let hinge, var fold else {
            return
        }
        fold.open(to: degrees)
        self.fold = fold
        hinge.open(to: fold.hinge)
        readOrientation()
    }

    /// Hears which screen a device that folds has lit.
    private func lit(_ displayID: UInt) {
        fold?.lit(displayID == cover?.displayID ? .cover : .inner)
        readOrientation()
    }
}

/// What a simulator is reached through: its screens, and its hinge.
///
/// Finding them blocks, so it is done on `SimulatorQueue`.
struct SimulatorParts: @unchecked Sendable {
    let inner: SDXSimulatorScreen
    let cover: SDXSimulatorScreen?
    let hinge: SDXSimulatorHinge?
    let reader: SDXSimulatorOrientationReader?

    init(of device: SimulatorDevice) throws {
        let screens = try SDXSimulatorScreen.screens(ofDeviceUDID: device.id)
        inner = screens[screens.count - 1]
        // A device with two screens folds, and has a hinge.
        cover = screens.count > 1 ? screens[0] : nil
        hinge = cover == nil ? nil : try? SDXSimulatorHinge(deviceUDID: device.id)
        reader = cover == nil ? try? SDXSimulatorOrientationReader(deviceUDID: device.id) : nil
    }
}
