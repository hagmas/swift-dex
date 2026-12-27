import CoreGraphics
import Foundation
import SwiftDexDevice

/// The shape of an emulator's screen, as Android describes it.
///
/// The picture of the screen is a plain rectangle, with neither its round
/// corners nor the hole its camera looks out of.
struct EmulatorShape: Equatable, Sendable {
    /// The radius of the screen's corners, in pixels.
    var cornerRadius: CGFloat = 0

    /// The hole the camera looks out of, if there is one, and it is round.
    var camera: DeviceFrame.Camera?

    /// How many pixels a point of Android's, a dp, is.
    var density: CGFloat = 1

    /// Reads the built-in display's line in what `dumpsys display` says.
    init(display: String) {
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

    /// The device to draw for a screen of the given size, in pixels.
    func frame(screenSize size: CGSize) -> DeviceFrame {
        // What Android itself calls a tablet.
        let isTablet = min(size.width, size.height) / density >= 600
        // One that says its corners are square, or nearly, is more likely not
        // to know: it is rounded a little, as devices are.
        let usual = (isTablet ? 14 : 20) * density
        let radius = cornerRadius < usual / 3 ? usual : cornerRadius
        return DeviceFrame(
            family: isTablet ? .tablet : .phone,
            screenSize: size,
            cornerRadiusFraction: size.width > 0 ? min(radius / size.width, Self.roundestCorner) : 0,
            make: .android,
            camera: camera
        )
    }
}
