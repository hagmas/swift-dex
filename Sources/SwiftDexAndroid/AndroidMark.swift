import AppKit
import SwiftUI

/// The head of the Android robot, which stands for Android as the Apple logo
/// does for Apple's devices.
///
/// The Android robot is reproduced or modified from work created and shared by
/// Google and used according to terms described in the Creative Commons 3.0
/// Attribution License.
enum AndroidMark {
    /// The robot as wide as a symbol beside a line of text, coloured as the
    /// text is.
    @MainActor static let image = Image(nsImage: template(width: 16))

    /// What the drawing is measured in: as wide as the head, and from the tips
    /// of its antennae to its chin.
    static let size = CGSize(width: 22, height: 13)

    /// An image that a menu or a button colours, and that is drawn again for
    /// the size it is shown at.
    static func template(width: CGFloat) -> NSImage {
        let scale = width / size.width
        let image = NSImage(size: CGSize(width: width, height: size.height * scale), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else {
                return false
            }
            context.scaleBy(x: scale, y: scale)
            context.addPath(path)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Android"
        return image
    }

    /// The robot, from the top left.
    static var path: CGPath {
        let head = CGMutablePath()
        // A little less than half a circle.
        head.addArc(
            center: CGPoint(x: 11, y: 14),
            radius: 11.05,
            startAngle: .pi + asin(1 / 11.05),
            endAngle: -asin(1 / 11.05),
            clockwise: false
        )
        head.closeSubpath()

        let antennae = CGMutablePath()
        for side in [-1.0, 1.0] {
            antennae.move(to: CGPoint(x: 11 + side * 5, y: 5.5))
            antennae.addLine(to: CGPoint(x: 11 + side * 7.75, y: 0.7))
        }

        let eyes = CGMutablePath()
        for side in [-1.0, 1.0] {
            eyes.addEllipse(in: CGRect(x: 11 + side * 5 - 1.25, y: 7.75, width: 2.5, height: 2.5))
        }

        return
            head
            .union(antennae.copy(strokingWithWidth: 1.25, lineCap: .round, lineJoin: .round, miterLimit: 1))
            .subtracting(eyes)
    }
}
