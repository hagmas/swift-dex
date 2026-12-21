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
    var bezel: CGFloat { family == .tablet ? 0.038 : 0.035 }

    /// The metal band around the edge.
    var band: CGFloat { family == .tablet ? 0.015 : 0.014 }

    /// How far a button stands out from the band.
    var buttonDepth: CGFloat { family == .tablet ? 0.008 : 0.012 }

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

/// A device drawn upright around where its screen goes.
///
/// It is the buttons, the body, and the black glass around the screen. The
/// screen itself is not drawn: it is laid over the glass.
struct DeviceBody: View {
    let frame: DeviceFrame

    /// The screen's width, which every other measure follows.
    let screenWidth: CGFloat

    var body: some View {
        let width = screenWidth
        let height = width * frame.screenAspectRatio
        let radius = width * frame.cornerRadiusFraction
        let bezel = width * frame.bezel
        let band = width * frame.band
        let depth = width * frame.buttonDepth
        let body = CGSize(width: width + 2 * (bezel + band), height: height + 2 * (bezel + band))
        ZStack {
            buttons(body: body, depth: depth)
            RoundedRectangle(cornerRadius: radius + bezel + band, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.6), Color(white: 0.34), Color(white: 0.55)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: body.width, height: body.height)
            RoundedRectangle(cornerRadius: radius + bezel, style: .continuous)
                .fill(.black)
                .frame(width: width + 2 * bezel, height: height + 2 * bezel)
        }
        .frame(width: body.width + 2 * depth, height: body.height + 2 * depth)
    }

    /// The buttons, each standing out from the body's edge by `depth`, half
    /// of it hidden behind the body.
    private func buttons(body: CGSize, depth: CGFloat) -> some View {
        ZStack {
            ForEach(Array(frame.buttons.enumerated()), id: \.offset) { _, button in
                let isAcross = button.edge == .top || button.edge == .bottom
                let side = isAcross ? body.width : body.height
                let length = side * button.length
                let along = depth + side * (button.start + button.length / 2)
                RoundedRectangle(cornerRadius: depth, style: .continuous)
                    .fill(Color(white: 0.42))
                    .frame(width: isAcross ? length : 2 * depth, height: isAcross ? 2 * depth : length)
                    .position(
                        x: isAcross ? along : (button.edge == .leading ? depth : body.width + depth),
                        y: isAcross ? (button.edge == .top ? depth : body.height + depth) : along
                    )
            }
        }
        .frame(width: body.width + 2 * depth, height: body.height + 2 * depth)
    }
}
