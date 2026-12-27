import CoreVideo
import QuartzCore
import SwiftDexDevice
import SwiftUI

/// An emulator while it is connected: its screen, live, and what is done to
/// it, touching and turning it.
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

    /// Whether the emulator has ended the connection.
    private(set) var isEnded = false

    @ObservationIgnored private let emulator: Emulator
    @ObservationIgnored private let link: EmulatorLink

    /// The size of the screen's picture, in pixels.
    @ObservationIgnored private var size = CGSize.zero

    /// The picture shown, and the one before it, which may still be on the
    /// display: kept, so that the decoder does not draw the next into it.
    @ObservationIgnored private var pictures: [CVPixelBuffer] = []

    /// The layers showing the screen.
    @ObservationIgnored private let layers = NSHashTable<CALayer>.weakObjects()

    init(_ emulator: Emulator, link: EmulatorLink) {
        self.emulator = emulator
        self.link = link
        quarterTurns = link.quarterTurns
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

    /// One that folds is not drawn folding: the screen that is lit is drawn
    /// flat.
    var hinge: Double? { nil }

    func addLayer(_ layer: CALayer, onCover: Bool) {
        guard !onCover else {
            return
        }
        layers.add(layer)
        layer.contents = pictures.last.flatMap { CVPixelBufferGetIOSurface($0)?.takeUnretainedValue() }
    }

    private func show(_ picture: CVPixelBuffer) {
        pictures = pictures.suffix(1) + [picture]
        let surface = CVPixelBufferGetIOSurface(picture)?.takeUnretainedValue()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in layers.allObjects {
            layer.contents = surface
        }
        CATransaction.commit()
        let size = CGSize(width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture))
        if size != self.size {
            self.size = size
            frame = link.shape.frame(screenSize: size)
        }
    }

    // MARK: Touching

    /// Android finds the bottom edge by itself, so the edge a touch starts
    /// from is not passed on.
    func touch(_ phase: TouchPhase, at location: CGPoint, from edge: ScreenEdge?, onCover: Bool) {
        guard size != .zero else {
            return
        }
        let action: ScrcpyMessages.TouchAction =
            switch phase {
            case .began: .down
            case .moved: .move
            case .ended: .up
            }
        link.connection.send(ScrcpyMessages.touch(action, at: location, screenSize: size))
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

    /// Reads which way up the emulator is held: it may have been turned from
    /// its own window.
    func readOrientation() async {
        held(
            await AndroidQueue.run { [link, emulator] in
                EmulatorLink.quarterTurns(of: emulator, through: link.adb)
            }
        )
    }

    private func held(_ turns: Int?) {
        if let turns, turns != quarterTurns {
            quarterTurns = turns
        }
    }

    /// How a device that does not fold is folded is no one's to say.
    func open(to degrees: Double) {}
}

/// What an emulator is reached through, and what it said of itself as it was
/// connected to.
///
/// Making one blocks, so it is done on `AndroidQueue`.
struct EmulatorLink: Sendable {
    let adb: ADB
    let shape: EmulatorShape
    let quarterTurns: Int
    let connection: ScrcpyConnection

    init(to emulator: Emulator, through adb: ADB) throws {
        self.adb = adb
        shape = EmulatorShape(
            display: try adb.run(
                ["shell", "dumpsys display | grep -m1 'DisplayDeviceInfo{\"Built-in'"],
                on: emulator.serial
            )
        )
        quarterTurns = Self.quarterTurns(of: emulator, through: adb) ?? 0
        connection = try ScrcpyConnection(to: emulator, through: adb)
    }

    /// The quarter turns, clockwise, an emulator is held turned, or `nil` if
    /// it does not say or lies flat.
    static func quarterTurns(of emulator: Emulator, through adb: ADB) -> Int? {
        (try? adb.run(["emu", "sensor", "get", "acceleration"], on: emulator.serial)).flatMap(quarterTurns(acceleration:))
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
