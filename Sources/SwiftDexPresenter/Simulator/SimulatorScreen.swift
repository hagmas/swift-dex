import AppKit
import SimulatorBridge
import SwiftUI

/// A simulator's screen, live, in the device drawn around it, taking clicks
/// and drags as touches, and turned as the device is.
///
/// The surface the device draws into stays upright however the device is
/// turned, with the interface drawn turned in it. So the device and its
/// screen are turned together, as one, to stand the interface upright, and
/// the turn is animated, as the Simulator app animates it.
struct SimulatorDeviceView: View {
    let link: SimulatorLink

    /// How long the device takes to turn.
    static let turnDuration = 0.45

    /// The quarter turns, clockwise, the device is shown turned, counted on
    /// from the last rather than taken round to four, so that a turn is
    /// always animated the short way round.
    @State private var turns = 0

    var body: some View {
        let frame = deviceFrame
        GeometryReader { proxy in
            let width = frame.screenWidth(fitting: proxy.size, quarterTurns: turns)
            ZStack {
                DrawnDevice(
                    link: link,
                    geometry: SimulatorDeviceGeometry(frame: frame, screenWidth: width, turns: Double(turns))
                )
                if link.surface == nil {
                    VStack(spacing: 8) {
                        Image(systemName: "iphone.slash")
                            .font(.largeTitle)
                        Text(link.device == nil ? "No simulator connected" : "Connecting…")
                    }
                    .foregroundStyle(.secondary)
                    .environment(\.colorScheme, .dark)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(.easeInOut(duration: Self.turnDuration), value: turns)
        .onChange(of: link.orientation.quarterTurns, initial: true) { old, new in
            var step = ((new - turns) % 4 + 4) % 4
            if step == 3 {
                step = -1
            }
            // Shown as it is at first, and turned only after.
            var transaction = Transaction()
            transaction.disablesAnimations = old == new
            withTransaction(transaction) {
                turns += step
            }
        }
    }

    /// The device to draw: the one connected, or a phone while there is none.
    private var deviceFrame: DeviceFrame {
        if let surface = link.surface {
            return DeviceFrame(
                family: link.device?.family ?? .phone,
                screenSize: CGSize(width: IOSurfaceGetWidth(surface), height: IOSurfaceGetHeight(surface)),
                cornerRadiusFraction: link.cornerRadiusFraction
            )
        }
        return DeviceFrame(family: .phone, screenSize: CGSize(width: 1206, height: 2622), cornerRadiusFraction: 0.15)
    }
}

/// How the device is drawn, in the middle of the view showing it.
struct SimulatorDeviceGeometry: Equatable {
    /// The device's shape.
    let frame: DeviceFrame

    /// The screen's width as it stands upright, which every other measure
    /// follows.
    var screenWidth: CGFloat

    /// The quarter turns, clockwise, it is shown turned, counted on from the
    /// last, as `SimulatorDeviceView` counts them: a fraction of one part way
    /// through a turn.
    var turns: Double

    /// The quarter turns, clockwise, it is shown turned once a turn has ended.
    var quarterTurns: Int { Int(turns.rounded()) }
}

/// The device, drawn in layers, with its screen live, taking clicks and drags
/// on the screen as touches.
///
/// It is animated by SwiftUI, not Core Animation: SwiftUI gives it every
/// frame of a turn, in step with everything else SwiftUI draws, such as the
/// device growing as it comes. An animation of Core Animation's own starts a
/// frame sooner than SwiftUI's. SwiftUI does not animate a view of AppKit's
/// itself, so the view is made again, in a view SwiftUI does animate, every
/// frame, and lays its layers out at once.
struct DrawnDevice: View, @MainActor Animatable {
    let link: SimulatorLink

    var geometry: SimulatorDeviceGeometry

    var body: some View {
        SimulatorDeviceRepresentable(link: link, geometry: geometry)
    }

    var animatableData: AnimatablePair<CGFloat, Double> {
        get { AnimatablePair(geometry.screenWidth, geometry.turns) }
        set {
            geometry.screenWidth = newValue.first
            geometry.turns = newValue.second
        }
    }
}

/// The view of AppKit's the device is drawn in, as it is in one frame.
private struct SimulatorDeviceRepresentable: NSViewRepresentable {
    let link: SimulatorLink

    let geometry: SimulatorDeviceGeometry

    func makeNSView(context: Context) -> SimulatorDeviceLayerView {
        let view = SimulatorDeviceLayerView(link: link)
        view.show(geometry)
        link.addLayer(view.surfaceLayer)
        return view
    }

    func updateNSView(_ view: SimulatorDeviceLayerView, context: Context) {
        view.show(geometry)
    }
}

/// The simulator shown over a talk's slides: the device, in the middle, on the
/// slides dimmed behind it.
///
/// The dimming fades in and out over the whole of the slides; only the device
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
                    SimulatorDeviceView(link: link)
                        .padding(proxy.size.height * 0.06)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    TurnButton(link: link)
                        .padding(proxy.size.height * 0.03)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .transition(.opacity)
                }
            }
        }
    }
}

/// Turns the simulator a quarter turn counterclockwise, as its symbol shows.
private struct TurnButton: View {
    let link: SimulatorLink

    var body: some View {
        Button {
            link.turnCounterclockwise()
        } label: {
            Image(systemName: "rectangle.portrait.rotate")
                .font(.title2)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help("Turn the simulator")
        .disabled(link.surface == nil)
    }
}
