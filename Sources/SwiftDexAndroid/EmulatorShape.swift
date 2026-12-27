import CoreGraphics
import Foundation
import SwiftDexDevice

/// The shape of one of an emulator's screens, as Android describes it.
///
/// The picture of the screen is a plain rectangle, with neither its round
/// corners nor the hole its camera looks out of.
struct EmulatorShape: Equatable, Sendable {
    /// How large it is, upright, in pixels.
    var size = CGSize.zero

    /// The radius of the screen's corners, in pixels.
    var cornerRadius: CGFloat = 0

    /// The hole the camera looks out of, if there is one, and it is round.
    var camera: DeviceFrame.Camera?

    /// How many pixels a point of Android's, a dp, is.
    var density: CGFloat = 1

    /// Reads a display's line in what `dumpsys display` says.
    init(display: String) {
        if let read = display.firstMatch(of: /(\d+) x (\d+),/), let width = Double(read.1), let height = Double(read.2) {
            size = CGSize(width: width, height: height)
        }
        if let radius = display.firstMatch(of: /RoundedCorner\{position=TopLeft, radius=(\d+)/)?.1 {
            cornerRadius = Double(radius) ?? 0
        }
        if let dpi = display.firstMatch(of: /density (\d+)/)?.1 {
            density = (Double(dpi) ?? 160) / 160
        }
        // The hole is a path, which for a round one starts at its right and
        // goes round in arcs: from the left of the screen if it says so, and
        // from the middle or the right if not.
        if let spec = display.firstMatch(of: /cutoutSpec=\{([^}]*)\}/)?.1,
            let circle = spec.firstMatch(of: /^\s*m\s*([\d.\-]+),([\d.\-]+)\s*a\s*([\d.]+),([\d.]+)\s/),
            circle.3 == circle.4,
            let x = Double(circle.1), let y = Double(circle.2), let radius = Double(circle.3),
            let width = display.firstMatch(of: /physicalDisplayWidth=(\d+)/).flatMap({ Double($0.1) })
        {
            let start = spec.contains("@left") ? 0 : spec.contains("@right") ? width : width / 2
            camera = DeviceFrame.Camera(center: CGPoint(x: start + x - radius, y: y), radius: radius)
        }
    }

    /// The roundest a screen's corners are drawn, as a fraction of its width.
    ///
    /// An emulator may say they are rounder than its own interface leaves
    /// room for, which would cut off the clock in the corner.
    static let roundestCorner: CGFloat = 100 / 1080

    /// Whether a screen of the given size, in pixels, is what Android itself
    /// calls a tablet's.
    private func isTablet(_ size: CGSize) -> Bool {
        min(size.width, size.height) / density >= 600
    }

    /// The radius of the corners of a screen of the given size, in pixels, as
    /// a fraction of its width.
    func cornerRadiusFraction(screenSize size: CGSize) -> CGFloat {
        // One that says its corners are square, or nearly, is more likely not
        // to know: it is rounded a little, as devices are.
        let usual = (isTablet(size) ? 14 : 20) * density
        let radius = cornerRadius < usual / 3 ? usual : cornerRadius
        return size.width > 0 ? min(radius / size.width, Self.roundestCorner) : 0
    }

    /// The device to draw for a screen of the given size, in pixels, with the
    /// given outer screen if it folds.
    func frame(screenSize size: CGSize, cover: DeviceFrame.Cover? = nil) -> DeviceFrame {
        DeviceFrame(
            family: isTablet(size) ? .tablet : .phone,
            screenSize: size,
            cornerRadiusFraction: cornerRadiusFraction(screenSize: size),
            cover: cover,
            make: .android,
            camera: camera
        )
    }

    /// It as the outer screen of a device that folds as a book does, whose
    /// inner screen is the given one.
    func cover(of inner: EmulatorShape) -> DeviceFrame.Cover {
        // On a device both are about as tall, but an emulator's need not be
        // to one scale: the outer one is drawn no larger than fits on its
        // half.
        let scale = min(1, inner.size.height / size.height, inner.size.width / 2 / size.width)
        return DeviceFrame.Cover(
            screenSize: CGSize(width: size.width * scale, height: size.height * scale),
            hinge: .vertical,
            cornerRadiusFraction: cornerRadiusFraction(screenSize: size),
            camera: camera.map {
                DeviceFrame.Camera(
                    center: CGPoint(x: $0.center.x * scale, y: $0.center.y * scale),
                    radius: $0.radius * scale
                )
            }
        )
    }
}

/// An emulator's screens: one, or two if it folds.
struct EmulatorScreens: Equatable, Sendable {
    /// The only screen, or the inner one of a device that folds.
    let inner: EmulatorShape

    /// The outer screen of a device that folds as a book does.
    ///
    /// One that folds some other way is drawn flat, with the screen that is
    /// on.
    let cover: EmulatorShape?

    /// Every screen the device has, drawn folding or not.
    private let all: [EmulatorShape]

    /// Reads the built-in displays' lines in what `dumpsys display` says, and
    /// where the device folds after them: "fold-[1038,0,1038,2152]".
    init(displays: String) {
        var all: [EmulatorShape] = []
        for line in displays.split(whereSeparator: \.isNewline) where line.contains("DisplayDeviceInfo{") {
            let shape = EmulatorShape(display: String(line))
            if !all.contains(shape) {
                all.append(shape)
            }
        }
        self.all = all
        let bySize = all.sorted { $0.size.width * $0.size.height > $1.size.width * $1.size.height }
        inner = bySize.first ?? EmulatorShape(display: "")
        // Down the screen: from its top to its bottom, at one place across.
        let isBook = displays.firstMatch(of: /fold-\[(\d+),\d+,(\d+),\d+\]/).map { $0.1 == $0.2 } ?? false
        cover = isBook && bySize.count == 2 && bySize.allSatisfy { $0.size != .zero } ? bySize[1] : nil
    }

    /// Whether a picture of the given size is of the outer screen.
    func isCover(_ size: CGSize) -> Bool {
        cover.map { distance($0, from: size) < distance(inner, from: size) } ?? false
    }

    /// The device to draw when the screen that is on has a picture of the
    /// given size.
    func frame(screenSize size: CGSize) -> DeviceFrame {
        if let cover {
            return inner.frame(screenSize: inner.size, cover: cover.cover(of: inner))
        }
        let lit = all.min { distance($0, from: size) < distance($1, from: size) } ?? inner
        return lit.frame(screenSize: size)
    }

    /// How unlike a screen's shape a picture's is: a video may be a few
    /// pixels off the screen's size.
    private func distance(_ shape: EmulatorShape, from size: CGSize) -> CGFloat {
        abs(shape.size.width - size.width) + abs(shape.size.height - size.height)
    }
}
