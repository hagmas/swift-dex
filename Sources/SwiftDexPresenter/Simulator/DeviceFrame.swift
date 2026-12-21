import QuartzCore
import SimulatorBridge
import SwiftUI

/// The shape of a device drawn around a simulator's screen: how wide its
/// glass and its band are, and where its buttons stand.
///
/// Every measure is a fraction of the screen's width as it stands upright,
/// so the device is the same shape at any size and either way up. It is
/// drawn, not a picture of one, and stands for any iPhone or iPad, not one
/// model.
struct DeviceFrame: Equatable {
    /// Whether an iPhone or an iPad is drawn.
    let family: SimulatorDeviceFamily

    /// The screen's size as it stands upright: only the ratio of its sides
    /// counts.
    let screenSize: CGSize

    /// The radius of the screen's corners, as a fraction of its width.
    let cornerRadiusFraction: CGFloat

    /// A button on the device's side.
    struct Button: Equatable {
        /// The side it stands on, of the device upright.
        let edge: Edge

        /// Where it starts along that side, from the side's top or left end,
        /// and how long it is, as fractions of the side.
        let start: CGFloat
        let length: CGFloat
    }

    /// The black glass between the screen and the body.
    var bezel: CGFloat { family == .tablet ? 0.02 : 0.025 }

    /// The metal band around the edge.
    var band: CGFloat { 0.007 }

    /// How far a button stands out from the band.
    var buttonDepth: CGFloat { family == .tablet ? 0.008 : 0.012 }

    /// How thick the device is, front to back.
    var thickness: CGFloat { family == .tablet ? 0.035 : 0.1 }

    /// The buttons: on an iPhone, the action button and the volume buttons on
    /// the left and the side button on the right; on an iPad, the top button
    /// at the top, near its right end, and the volume buttons at the top of
    /// the right side.
    var buttons: [Button] {
        switch family {
        case .tablet:
            [
                Button(edge: .top, start: 0.865, length: 0.066),
                Button(edge: .trailing, start: 0.067, length: 0.039),
                Button(edge: .trailing, start: 0.116, length: 0.04),
            ]
        default:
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
}

/// A device drawn in layers around its screen, upright, and turned as one.
///
/// The device has depth: its body is a face with slices behind it, and its
/// buttons stand out from its side part way back, so it reads as a solid
/// when it is seen at an angle. Seen from the front, as it is now, only the
/// face and the buttons' ends show.
@MainActor
final class DeviceLayers {
    /// The device, laid out around its middle: turned as a whole, with every
    /// part keeping its depth.
    let layer = CATransformLayer()

    /// The screen, in the middle: the layer the surface is shown in.
    let screen = CALayer()

    private let shadow = CALayer()
    private let body = CAGradientLayer()
    private let glass = CALayer()
    private var slices: [CALayer] = []
    private var buttons: [CALayer] = []

    /// The device the layers are laid out for, so that its buttons are made
    /// only when it changes.
    private var frame: DeviceFrame?

    /// How many slices give the body its depth, and each button its depth.
    ///
    /// Every part stands at its depth by its `zPosition`, which orders it
    /// among the others as well.
    private static let bodySlices = 10
    private static let buttonSlices = 4

    init() {
        shadow.shadowColor = NSColor.black.cgColor
        shadow.shadowOpacity = 0.45
        layer.addSublayer(shadow)
        for index in 0..<Self.bodySlices {
            let slice = CALayer()
            let shade = 0.34 - 0.14 * CGFloat(index) / CGFloat(Self.bodySlices - 1)
            slice.backgroundColor = NSColor(white: shade, alpha: 1).cgColor
            slice.cornerCurve = .continuous
            slices.append(slice)
            layer.addSublayer(slice)
        }
        body.colors = [0.6, 0.34, 0.55].map { NSColor(white: $0, alpha: 1).cgColor }
        body.startPoint = CGPoint(x: 0, y: 0)
        body.endPoint = CGPoint(x: 1, y: 1)
        body.cornerCurve = .continuous
        layer.addSublayer(body)
        glass.backgroundColor = NSColor.black.cgColor
        glass.cornerCurve = .continuous
        layer.addSublayer(glass)
        screen.backgroundColor = NSColor.black.cgColor
        screen.contentsGravity = .resize
        screen.masksToBounds = true
        screen.cornerCurve = .continuous
        layer.addSublayer(screen)
    }

    /// Lays the device out for a screen of the given width, upright, then
    /// turns it the given quarter turns clockwise: a fraction of one part way
    /// through a turn.
    func lay(_ frame: DeviceFrame, screenWidth width: CGFloat, turns: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if frame != self.frame {
            makeButtons(for: frame)
            self.frame = frame
        }
        let height = width * frame.screenAspectRatio
        let radius = width * frame.cornerRadiusFraction
        let bezel = width * frame.bezel
        let band = width * frame.band
        let depth = width * frame.buttonDepth
        let thickness = width * frame.thickness
        let bodySize = CGSize(width: width + 2 * (bezel + band), height: height + 2 * (bezel + band))
        let bodyRect = CGRect(origin: CGPoint(x: -bodySize.width / 2, y: -bodySize.height / 2), size: bodySize)
        let bodyRadius = radius + bezel + band

        for (index, slice) in slices.enumerated() {
            slice.frame = bodyRect
            slice.cornerRadius = bodyRadius
            slice.zPosition = -thickness * CGFloat(index + 1) / CGFloat(Self.bodySlices)
        }
        body.frame = bodyRect
        body.cornerRadius = bodyRadius
        glass.frame = bodyRect.insetBy(dx: band, dy: band)
        glass.cornerRadius = radius + bezel
        screen.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        screen.position = .zero
        screen.cornerRadius = radius

        for (index, button) in buttons.enumerated() {
            let shape = frame.buttons[index / Self.buttonSlices]
            let isAcross = shape.edge == .top || shape.edge == .bottom
            let side = isAcross ? bodySize.width : bodySize.height
            let length = side * shape.length
            // Along the side from its top or left end, and half of it hidden in the body.
            let along = side * (shape.start + shape.length / 2) - side / 2
            let out: CGFloat =
                switch shape.edge {
                case .top: -bodySize.height / 2
                case .bottom: bodySize.height / 2
                case .leading: -bodySize.width / 2
                default: bodySize.width / 2
                }
            button.bounds = CGRect(
                x: 0,
                y: 0,
                width: isAcross ? length : 2 * depth,
                height: isAcross ? 2 * depth : length
            )
            button.position = isAcross ? CGPoint(x: along, y: out) : CGPoint(x: out, y: along)
            button.cornerRadius = depth
            // Through the middle of the body's depth, so it stands on the side.
            let slice = CGFloat(index % Self.buttonSlices)
            button.zPosition = -thickness * (0.25 + 0.5 * slice / CGFloat(Self.buttonSlices - 1))
        }

        let angle = turns * .pi / 2
        layer.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        // The shadow falls down the screen however the device is turned.
        shadow.frame = bodyRect
        shadow.zPosition = -thickness
        shadow.shadowPath = CGPath(
            roundedRect: CGRect(origin: .zero, size: bodySize),
            cornerWidth: bodyRadius,
            cornerHeight: bodyRadius,
            transform: nil
        )
        shadow.shadowRadius = width * 0.06
        let fall = width * 0.02
        shadow.shadowOffset = CGSize(width: fall * sin(angle), height: fall * cos(angle))
    }

    /// Makes the buttons the device has, each as slices one behind another.
    private func makeButtons(for frame: DeviceFrame) {
        buttons.forEach { $0.removeFromSuperlayer() }
        buttons = frame.buttons.flatMap { _ in
            (0..<Self.buttonSlices).map { index in
                let button = CALayer()
                let shade = 0.42 - 0.1 * CGFloat(index) / CGFloat(Self.buttonSlices - 1)
                button.backgroundColor = NSColor(white: shade, alpha: 1).cgColor
                button.cornerCurve = .continuous
                return button
            }
        }
        buttons.forEach { layer.addSublayer($0) }
    }
}
