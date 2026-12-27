import SwiftUI

/// Whether a device is a phone or a tablet.
package enum DeviceFamily: Sendable {
    case phone, tablet
}

/// Whose devices one is drawn after: their metal, and where their buttons
/// are.
package enum DeviceMake: Sendable {
    /// Bright metal, right around the glass.
    case apple

    /// Dark metal, a thin bright edge with a wider, darker ring inside it.
    case android
}

/// The shape of a device drawn around a device's screen: how wide its
/// glass and its band are, and where its buttons stand.
///
/// Every measure is a fraction of the screen's width as it stands upright,
/// so the device is the same shape at any size and either way up. It is
/// drawn, not a picture of one, and stands for any phone or tablet, not one
/// model.
///
/// A device that folds is drawn open, with its hinge across the middle of
/// its inner screen as that stands upright, and its outer screen on the back
/// of the half that turns over to close it.
package struct DeviceFrame: Equatable {
    /// Whether a phone or a tablet is drawn.
    let family: DeviceFamily

    /// The screen's size as it stands upright: only the ratio of its sides
    /// counts.
    let screenSize: CGSize

    /// The radius of the screen's corners, as a fraction of its width.
    let cornerRadiusFraction: CGFloat

    /// The outer screen of a device that folds, or `nil` for one that does
    /// not.
    let cover: Cover?

    /// Whose devices it is drawn after.
    let make: DeviceMake

    /// The hole in the screen its camera looks out of, where the picture of
    /// the screen does not have it.
    let camera: Camera?

    /// A round hole in the screen, as it stands upright, in the same units
    /// as the screen's size.
    package struct Camera: Equatable, Sendable {
        /// Its middle, from the screen's top left.
        package let center: CGPoint
        package let radius: CGFloat

        package init(center: CGPoint, radius: CGFloat) {
            self.center = center
            self.radius = radius
        }
    }

    /// The outer screen of a device that folds.
    package struct Cover: Equatable {
        /// Its size as it stands upright, in the same units as the inner
        /// screen's: the two are drawn to one scale.
        let screenSize: CGSize

        package init(screenSize: CGSize) {
            self.screenSize = screenSize
        }
    }

    package init(
        family: DeviceFamily,
        screenSize: CGSize,
        cornerRadiusFraction: CGFloat,
        cover: Cover? = nil,
        make: DeviceMake = .apple,
        camera: Camera? = nil
    ) {
        self.family = family
        self.screenSize = screenSize
        self.cornerRadiusFraction = cornerRadiusFraction
        self.cover = cover
        self.make = make
        self.camera = camera
    }

    /// A button on the device's side.
    struct Button: Equatable {
        /// The side it stands on, of the device upright.
        let edge: Edge

        /// Where it starts along that side, from the side's top or left end,
        /// and how long it is, as fractions of the side.
        let start: CGFloat
        let length: CGFloat
    }

    /// What is between the screen and the band: the black glass, and the ring
    /// around it if there is one.
    var bezel: CGFloat { family == .tablet ? 0.02 : 0.025 }

    /// The darker ring of metal inside the band, which Android's devices are
    /// drawn with: it takes the outer part of the bezel.
    var ring: CGFloat { make == .android ? bezel * 0.58 : 0 }

    /// The metal band around the edge.
    var band: CGFloat { 0.007 }

    /// How far a button stands out from the band.
    var buttonDepth: CGFloat { family == .tablet ? 0.008 : 0.012 }

    /// How thick the device is, front to back: each half of one that folds.
    var thickness: CGFloat { cover != nil ? 0.03 : family == .tablet ? 0.035 : 0.1 }

    /// The buttons: on an iPhone, the action button and the volume buttons on
    /// the left and the side button on the right; on an iPad, the top button
    /// at the top, near its right end, and the volume buttons at the top of
    /// the right side; on an Android phone, the power button on the right,
    /// over the volume buttons, which are one; none on an Android tablet, as
    /// they are anywhere, and none yet on a device that folds.
    var buttons: [Button] {
        // Where a device that folds has its buttons is not drawn yet.
        if cover != nil {
            return []
        }
        if make == .android {
            return family == .tablet
                ? []
                : [
                    Button(edge: .trailing, start: 0.31, length: 0.052),
                    Button(edge: .trailing, start: 0.427, length: 0.133),
                ]
        }
        return switch family {
        case .tablet:
            [
                Button(edge: .top, start: 0.865, length: 0.066),
                Button(edge: .trailing, start: 0.067, length: 0.039),
                Button(edge: .trailing, start: 0.116, length: 0.04),
            ]
        case .phone:
            [
                Button(edge: .leading, start: 0.19, length: 0.045),
                Button(edge: .leading, start: 0.26, length: 0.08),
                Button(edge: .leading, start: 0.355, length: 0.08),
                Button(edge: .trailing, start: 0.29, length: 0.12),
            ]
        }
    }

    /// The screen's height over its width, upright.
    var screenAspectRatio: CGFloat {
        screenSize.width > 0 ? screenSize.height / screenSize.width : 2
    }

    /// The device upright, for a screen one wide, with room for a button on
    /// every side, so that the screen is in its middle.
    var uprightSize: CGSize {
        let around = 2 * (bezel + band + buttonDepth)
        return CGSize(width: 1 + around, height: screenAspectRatio + around)
    }

    /// The screen's upright width at which the device, turned the given
    /// quarter turns, just fits in the given size.
    func screenWidth(fitting size: CGSize, quarterTurns: Int) -> CGFloat {
        let upright = uprightSize
        let isSideways = quarterTurns % 2 != 0
        let width = isSideways ? upright.height : upright.width
        let height = isSideways ? upright.width : upright.height
        return max(0, min(size.width / width, size.height / height))
    }

    /// How wide the box around the device is as it is turned and folded, for
    /// a screen one wide.
    ///
    /// A little more is drawn part way through a fold, as the outer edges
    /// come toward the viewer. It is left out, so that nothing drawn to a
    /// width shrinks as it folds.
    ///
    /// - Parameters:
    ///   - turns: The quarter turns it is turned: a fraction of one part way
    ///     through a turn.
    ///   - hinge: How far a device that folds is open, in degrees.
    /// - Returns: The box's width, in widths of the screen.
    func width(turns: Double, hinge: Double) -> CGFloat {
        var size = uprightSize
        if cover != nil {
            let looks = DeviceLayers.apparentSize(hinge: hinge)
            size.width *= min(1, looks.width)
            size.height *= min(1, looks.height)
        }
        let angle = turns * .pi / 2
        return size.width * abs(cos(angle)) + size.height * abs(sin(angle))
    }
}
