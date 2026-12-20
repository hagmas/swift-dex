import AppKit
import SwiftUI

/// A simulator's screen, live, in a phone drawn around it, taking clicks and
/// drags as touches.
///
/// The phone is drawn, not a picture of one: a body, the black glass around
/// the screen, and the buttons on its sides, sized from the screen. It
/// stands for any phone, not one model.
struct SimulatorPhone: View {
    let link: SimulatorLink

    var body: some View {
        if let surface = link.surface {
            PhoneFrame(
                screenSize: CGSize(width: IOSurfaceGetWidth(surface), height: IOSurfaceGetHeight(surface)),
                cornerRadiusFraction: link.cornerRadiusFraction
            ) {
                SimulatorScreen(link: link)
            }
        }
        else {
            PhoneFrame(screenSize: CGSize(width: 1206, height: 2622), cornerRadiusFraction: 0.15) {
                VStack(spacing: 8) {
                    Image(systemName: "iphone.slash")
                        .font(.largeTitle)
                    Text(link.device == nil ? "No simulator connected" : "Connecting…")
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
            }
            .environment(\.colorScheme, .dark)
        }
    }
}

/// The screen alone: the surface the simulator draws into, shown in a layer,
/// taking clicks and drags as touches.
struct SimulatorScreen: NSViewRepresentable {
    let link: SimulatorLink

    func makeNSView(context: Context) -> SimulatorScreenView {
        let view = SimulatorScreenView(link: link)
        view.wantsLayer = true
        let layer = CALayer()
        layer.contentsGravity = .resize
        view.layer = layer
        link.addLayer(layer)
        return view
    }

    func updateNSView(_ view: SimulatorScreenView, context: Context) {}
}

/// A phone drawn around its screen.
///
/// Every measure is a fraction of the screen's width, so the phone is the
/// same shape at any size.
struct PhoneFrame<Screen: View>: View {
    /// The screen's size, for its shape: only the ratio of its sides counts.
    let screenSize: CGSize

    /// The radius of the screen's corners, as a fraction of its width.
    let cornerRadiusFraction: CGFloat

    @ViewBuilder let screen: Screen

    /// The black glass between the screen and the body.
    private static var bezel: CGFloat { 0.035 }

    /// The metal band around the edge.
    private static var band: CGFloat { 0.014 }

    /// How far a button stands out from the band.
    private static var buttonDepth: CGFloat { 0.012 }

    var body: some View {
        GeometryReader { proxy in
            let phone = phoneSize(fitting: proxy.size)
            let unit = phone.width / (1 + 2 * (Self.bezel + Self.band + Self.buttonDepth))
            drawn(unit: unit)
                .frame(width: phone.width, height: phone.height)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(phoneAspectRatio, contentMode: .fit)
    }

    /// The phone at the given screen width.
    private func drawn(unit width: CGFloat) -> some View {
        let height = width * screenSize.height / screenSize.width
        let radius = width * cornerRadiusFraction
        let bezel = width * Self.bezel
        let band = width * Self.band
        let depth = width * Self.buttonDepth
        let body = CGSize(width: width + 2 * (bezel + band), height: height + 2 * (bezel + band))
        return ZStack {
            buttons(body: body, depth: depth)
            RoundedRectangle(cornerRadius: radius + bezel + band, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.55), Color(white: 0.32), Color(white: 0.5)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: body.width, height: body.height)
            RoundedRectangle(cornerRadius: radius + bezel, style: .continuous)
                .fill(.black)
                .frame(width: width + 2 * bezel, height: height + 2 * bezel)
            screen
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .shadow(color: .black.opacity(0.45), radius: width * 0.06, y: width * 0.02)
    }

    /// The buttons on the sides: the action button and the volume buttons on
    /// the left, the side button on the right.
    private func buttons(body: CGSize, depth: CGFloat) -> some View {
        let left: [(top: CGFloat, length: CGFloat)] = [(0.19, 0.045), (0.26, 0.08), (0.355, 0.08)]
        let right: [(top: CGFloat, length: CGFloat)] = [(0.29, 0.12)]
        return ZStack {
            ForEach(Array(left.enumerated()), id: \.offset) { _, spec in
                button(length: body.height * spec.length, depth: depth * 2)
                    .position(x: depth, y: body.height * (spec.top + spec.length / 2))
            }
            ForEach(Array(right.enumerated()), id: \.offset) { _, spec in
                button(length: body.height * spec.length, depth: depth * 2)
                    .position(x: body.width + depth, y: body.height * (spec.top + spec.length / 2))
            }
        }
        .frame(width: body.width + 2 * depth, height: body.height)
    }

    private func button(length: CGFloat, depth: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: depth / 2, style: .continuous)
            .fill(Color(white: 0.4))
            .frame(width: depth, height: length)
    }

    /// The phone's width over its height, buttons included.
    private var phoneAspectRatio: CGFloat {
        let around = 2 * (Self.bezel + Self.band)
        let width = 1 + around + 2 * Self.buttonDepth
        let height = screenSize.height / screenSize.width + around
        return width / height
    }

    private func phoneSize(fitting size: CGSize) -> CGSize {
        let ratio = phoneAspectRatio
        if size.width / size.height > ratio {
            return CGSize(width: size.height * ratio, height: size.height)
        }
        return CGSize(width: size.width, height: size.width / ratio)
    }
}

/// The simulator shown over a talk's slides: the phone, in the middle, on the
/// slides dimmed behind it.
///
/// The dimming fades in and out over the whole of the slides; only the phone
/// grows as it comes, so no edge of the dimming is seen moving.
struct SimulatorStage: View {
    let link: SimulatorLink

    /// Whether the simulator is shown, which brings it in and takes it away.
    let isPresented: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if isPresented {
                    Color.black.opacity(0.35)
                        // Clicks land here, not on the slides under it.
                        .contentShape(Rectangle())
                        .transition(.opacity)
                    SimulatorPhone(link: link)
                        .padding(proxy.size.height * 0.06)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
    }
}
