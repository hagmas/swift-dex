import CoreVideo
import QuartzCore
import SwiftDexDevice
import SwiftUI

/// An emulator while it is connected: its screen, live, and what is done to
/// it, touching, turning and folding it.
///
/// It is made when an emulator is connected and gone when it is disconnected,
/// so nothing of one connection is left for the next.
@Observable
@MainActor
final class ConnectedEmulator: ConnectedDevice {
    /// The device's shape, once its first picture has come.
    private(set) var frame: DeviceFrame?

    /// The quarter turns, clockwise, the device is held turned.
    private(set) var quarterTurns: Int

    /// How far one that folds is open, in degrees.
    private(set) var hinge: Double?

    /// Whether the emulator has ended the connection.
    private(set) var isEnded = false

    @ObservationIgnored private let emulator: Emulator
    @ObservationIgnored private let link: EmulatorLink

    /// The only screen, or the inner one of a device that folds, and the
    /// outer one.
    ///
    /// Only the one that is on is sent: the other keeps its last picture, to
    /// be seen as the device folds.
    @ObservationIgnored private let inner = EmulatorDisplay()
    @ObservationIgnored private let cover = EmulatorDisplay()

    /// The size of the last picture, in pixels, and the screen it is of.
    @ObservationIgnored private var lit: (size: CGSize, isCover: Bool)?

    /// The angle to fold it to next, while it is being folded to another.
    @ObservationIgnored private var nextHinge: Double?
    @ObservationIgnored private var isFolding = false

    /// How often it has been folded from here, to tell what it said of its
    /// hinge before that from what it says after.
    @ObservationIgnored private var folds = 0

    init(_ emulator: Emulator, link: EmulatorLink) {
        self.emulator = emulator
        self.link = link
        quarterTurns = link.quarterTurns
        hinge = link.hinge
        let latest = LatestPicture()
        link.connection.start { [weak self] picture in
            latest.set(picture) {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if let picture = latest.take() {
                            self?.show(picture)
                        }
                    }
                }
            }
        } ended: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.isEnded = true
                }
            }
        }
    }

    /// Lets go of the emulator, for good.
    func stop() {
        link.connection.stop()
    }

    // MARK: Drawing

    func addLayer(_ layer: CALayer, onCover: Bool) {
        (onCover ? cover : inner).addLayer(layer)
    }

    private func show(_ picture: CVPixelBuffer) {
        let size = CGSize(width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture))
        let isCover = link.screens.isCover(size)
        (isCover ? cover : inner).show(picture)
        if size != lit?.size {
            lit = (size, isCover)
            let frame = link.screens.frame(screenSize: size)
            if frame != self.frame {
                self.frame = frame
            }
        }
    }

    // MARK: Touching

    /// Android finds the bottom edge by itself, so the edge a touch starts
    /// from is not passed on.
    func touch(_ phase: TouchPhase, at location: CGPoint, from edge: ScreenEdge?, onCover: Bool) {
        // A screen that is off takes no touches.
        guard let lit, lit.isCover == onCover else {
            return
        }
        let action: ScrcpyMessages.TouchAction =
            switch phase {
            case .began: .down
            case .moved: .move
            case .ended: .up
            }
        link.connection.send(ScrcpyMessages.touch(action, at: location, screenSize: lit.size))
    }

    func pressHome() {
        link.connection.send(ScrcpyMessages.press(.home))
    }

    var hasBack: Bool { true }

    func pressBack() {
        link.connection.send(ScrcpyMessages.press(.back))
    }

    // MARK: Turning

    /// The interface is taken to turn with the device.
    func interfaceTurns(onCover: Bool) -> Int { quarterTurns }

    /// Turns the emulator a quarter turn clockwise, as turning it in the hand
    /// would.
    ///
    /// The interface may not follow: an app that keeps upright stays so.
    func turnClockwise() {
        Task {
            let turned = await AndroidQueue.run { [link, emulator] in
                _ = try? link.adb.run(["emu", "rotate"], on: emulator.serial)
                return EmulatorLink.quarterTurns(of: emulator, through: link.adb)
            }
            held(turned)
        }
    }

    /// Reads how the emulator is held and folded: it may have been turned or
    /// folded from its own window.
    func readPose() async {
        let folds = folds
        let isFoldable = hinge != nil
        let (turns, hinge) = await AndroidQueue.run { [link, emulator] in
            (
                EmulatorLink.quarterTurns(of: emulator, through: link.adb),
                isFoldable ? EmulatorLink.hinge(of: emulator, through: link.adb) : nil
            )
        }
        held(turns)
        // Read before it was folded from here, it is out of date.
        if let hinge, hinge != self.hinge, folds == self.folds, !isFolding {
            self.hinge = hinge
        }
    }

    private func held(_ turns: Int?) {
        if let turns, turns != quarterTurns {
            quarterTurns = turns
        }
    }

    // MARK: Folding

    /// Folds the emulator to the given angle, in degrees.
    ///
    /// A slider asks for many angles in a row, faster than `adb` passes them
    /// on: those it has no time for are left out, but never the last.
    func open(to degrees: Double) {
        guard hinge != nil else {
            return
        }
        let degrees = min(max(degrees, 0), 180)
        hinge = degrees
        folds += 1
        nextHinge = degrees
        guard !isFolding else {
            return
        }
        isFolding = true
        Task {
            while let next = nextHinge {
                nextHinge = nil
                await AndroidQueue.run { [link, emulator] in
                    _ = try? link.adb.run(["emu", "sensor", "set", "hinge-angle0", "\(next)"], on: emulator.serial)
                }
            }
            isFolding = false
        }
    }
}

/// One of an emulator's screens: its last picture, in the layers showing it.
@MainActor
private final class EmulatorDisplay {
    /// The picture shown, and the one before it, which may still be on the
    /// display: kept, so that the decoder does not draw the next into it.
    private var pictures: [CVPixelBuffer] = []

    private let layers = NSHashTable<CALayer>.weakObjects()

    func addLayer(_ layer: CALayer) {
        layers.add(layer)
        layer.contents = surface
    }

    func show(_ picture: CVPixelBuffer) {
        pictures = pictures.suffix(1) + [picture]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in layers.allObjects {
            layer.contents = surface
        }
        CATransaction.commit()
    }

    private var surface: IOSurfaceRef? {
        pictures.last.flatMap { CVPixelBufferGetIOSurface($0)?.takeUnretainedValue() }
    }
}

/// What an emulator is reached through, and what it said of itself as it was
/// connected to.
///
/// Making one blocks, so it is done on `AndroidQueue`.
struct EmulatorLink: Sendable {
    let adb: ADB
    let screens: EmulatorScreens
    let quarterTurns: Int

    /// How far open one that is drawn folding is, in degrees.
    let hinge: Double?
    let connection: ScrcpyConnection

    init(to emulator: Emulator, through adb: ADB) throws {
        self.adb = adb
        // An older Android does not know what the last asks for.
        screens = EmulatorScreens(
            displays: try adb.run(
                [
                    "shell",
                    """
                    dumpsys display | grep 'DisplayDeviceInfo{"Built-in'; \
                    cmd overlay lookup android android:string/config_display_features || true
                    """,
                ],
                on: emulator.serial
            )
        )
        hinge = screens.cover == nil ? nil : Self.hinge(of: emulator, through: adb) ?? 180
        quarterTurns = Self.quarterTurns(of: emulator, through: adb) ?? 0
        connection = try ScrcpyConnection(to: emulator, through: adb)
    }

    /// The quarter turns, clockwise, an emulator is held turned, or `nil` if
    /// it does not say or lies flat.
    static func quarterTurns(of emulator: Emulator, through adb: ADB) -> Int? {
        (try? adb.run(["emu", "sensor", "get", "acceleration"], on: emulator.serial)).flatMap(quarterTurns(acceleration:))
    }

    /// How far open an emulator that folds is, in degrees, or `nil` if it does
    /// not say.
    static func hinge(of emulator: Emulator, through adb: ADB) -> Double? {
        (try? adb.run(["emu", "sensor", "get", "hinge-angle0"], on: emulator.serial)).flatMap(hinge(said:))
    }

    /// Reads "hinge-angle0 = 180".
    static func hinge(said: String) -> Double? {
        said.firstMatch(of: /hinge-angle0 = ([^\s:]+)/).flatMap { Double($0.1) }
    }

    /// Tells how a device is held by which of its sides is up, from what its
    /// accelerometer reads: "acceleration = 0:9.81:0", the last of them
    /// toward its face.
    static func quarterTurns(acceleration said: String) -> Int? {
        guard let read = said.firstMatch(of: /acceleration = ([^:\s]+):([^:\s]+):/),
            let right = Double(read.1), let up = Double(read.2),
            max(abs(right), abs(up)) > 5
        else {
            return nil
        }
        if abs(up) >= abs(right) {
            return up > 0 ? 0 : 2
        }
        return right < 0 ? 1 : 3
    }
}

/// The newest picture there is to show: one that comes before the last is
/// shown takes its place, so that a busy main thread falls no further behind.
private final class LatestPicture: @unchecked Sendable {
    private let lock = NSLock()
    private var picture: CVPixelBuffer?

    /// Puts a picture there, and calls `isFirst` if there was none.
    func set(_ new: CVPixelBuffer, isFirst: () -> Void) {
        let wasEmpty = lock.withLock {
            defer { picture = new }
            return picture == nil
        }
        if wasEmpty {
            isFirst()
        }
    }

    func take() -> CVPixelBuffer? {
        lock.withLock {
            defer { picture = nil }
            return picture
        }
    }
}
