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
/// A device that folds is drawn open, with its hinge across or down the
/// middle of its inner screen as that stands upright, and its outer screen on
/// the back of the half that turns over to close it.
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

        /// Which way the hinge runs, on the device as its inner screen stands
        /// upright: across its middle, or down it, as a book's spine does.
        let hinge: Axis

        /// The radius of its corners, as a fraction of its width, or 0 if the
        /// picture of it is rounded already.
        let cornerRadiusFraction: CGFloat

        /// The hole its camera looks out of, in the same units as its size.
        let camera: Camera?

        package init(
            screenSize: CGSize,
            hinge: Axis = .horizontal,
            cornerRadiusFraction: CGFloat = 0,
            camera: Camera? = nil
        ) {
            self.screenSize = screenSize
            self.hinge = hinge
            self.cornerRadiusFraction = cornerRadiusFraction
            self.camera = camera
        }

        /// The quarter turns, clockwise, it stands from the inner screen.
        var turns: Int { hinge == .horizontal ? DeviceLayers.coverTurns : 0 }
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

    /// How round the corners at the hinge of a device that folds are once it
    /// is closed, as a fraction of its other corners.
    ///
    /// An iPhone Duo's are nearly square, as its outer screen's are there. An
    /// Android device's outer screen is as round on either side, and the
    /// device around it nearly so.
    var spineRounding: CGFloat { make == .android ? 0.83 : 0.2 }

    /// How far the hinge's barrel stands out past the edge of a closed device:
    /// it tells one whose corners are round all about from one that does not
    /// fold.
    var spine: CGFloat { cover != nil && make == .android ? 0.022 : 0 }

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
        if let cover {
            // Along the hinge, only its edges look larger.
            let across = min(1, DeviceLayers.apparentSize(hinge: hinge).across)
            size.width *= cover.hinge == .vertical ? across : 1
            size.height *= cover.hinge == .horizontal ? across : 1
        }
        let angle = turns * .pi / 2
        return size.width * abs(cos(angle)) + size.height * abs(sin(angle))
    }
}
