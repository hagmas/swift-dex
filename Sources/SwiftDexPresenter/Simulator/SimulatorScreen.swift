import AppKit
import SimulatorBridge
import SwiftUI

/// A simulator's screen, live, in the device drawn around it, taking clicks
/// and drags as touches, and turned as the device is.
///
/// The surface the device draws into stays upright however the device is
/// turned, with the interface drawn turned in it. So the device and its
/// screen are turned together, as one, the way the device is held: an app
/// that turns with it stands upright, and one that does not lies on its side.
/// The turn is animated, as the Simulator app animates it. A device that
/// folds is turned so that the screen it is used by, as it is folded,
/// stands upright.
///
/// It shows one simulator for as long as it lives: another is shown in a view
/// of its own.
struct SimulatorDeviceView: View {
    /// The simulator connected, or `nil` while there is none.
    let simulator: ConnectedSimulator?

    /// Whether one is being connected to.
    let isConnecting: Bool

    /// How long the device takes to turn.
    static let turnDuration = 0.45

    /// How long a device that folds takes to fold or open.
    static let foldDuration = 0.6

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
                    simulator: simulator,
                    geometry: SimulatorDeviceGeometry(
                        frame: frame,
                        screenWidth: width,
                        turns: Double(turns),
                        hinge: simulator?.fold?.hinge ?? 180
                    )
                )
                if simulator?.inner.surface == nil {
                    VStack(spacing: 8) {
                        Image(systemName: "iphone.slash")
                            .font(.largeTitle)
                        Text(simulator == nil && !isConnecting ? "No simulator connected" : "Connecting…")
                    }
                    .foregroundStyle(.secondary)
                    .environment(\.colorScheme, .dark)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(.easeInOut(duration: Self.turnDuration), value: turns)
        .onChange(of: simulator?.quarterTurns ?? 0, initial: true) { old, new in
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
        if let simulator, let size = simulator.inner.size {
            return DeviceFrame(
                family: simulator.device.family,
                screenSize: size,
                cornerRadiusFraction: simulator.inner.cornerRadiusFraction,
                cover: simulator.cover?.size.map { DeviceFrame.Cover(screenSize: $0) }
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

    /// How far a device that folds is open, in degrees: 0 closed, 180 flat.
    var hinge: Double
}

/// The device, drawn in layers, with its screen live, taking clicks and drags
/// on the screen as touches, and turned and folded as SwiftUI animates it.
///
/// It is animated by SwiftUI, not Core Animation: SwiftUI gives it every
/// frame of a turn, in step with everything else SwiftUI draws, such as the
/// device growing as it comes. An animation of Core Animation's own starts a
/// frame sooner than SwiftUI's. SwiftUI does not animate a view of AppKit's
/// itself, so the view is made again, in a view SwiftUI does animate, every
/// frame, and lays its layers out at once.
struct DrawnDevice: View, @MainActor Animatable {
    let simulator: ConnectedSimulator?

    var geometry: SimulatorDeviceGeometry

    var body: some View {
        SimulatorDeviceRepresentable(simulator: simulator, geometry: geometry)
    }

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<Double, Double>> {
        get { AnimatablePair(geometry.screenWidth, AnimatablePair(geometry.turns, geometry.hinge)) }
        set {
            geometry.screenWidth = newValue.first
            geometry.turns = newValue.second.first
            geometry.hinge = newValue.second.second
        }
    }
}

/// The view of AppKit's the device is drawn in, as it is in one frame.
private struct SimulatorDeviceRepresentable: NSViewRepresentable {
    let simulator: ConnectedSimulator?

    let geometry: SimulatorDeviceGeometry

    func makeNSView(context: Context) -> SimulatorDeviceLayerView {
        let view = SimulatorDeviceLayerView(simulator: simulator)
        view.show(geometry)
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
                    SimulatorDeviceView(simulator: link.connected, isConnecting: link.device != nil)
                        // Made again for another simulator, since its layers
                        // are its simulator's for good.
                        .id(link.connected.map(ObjectIdentifier.init))
                        .padding(proxy.size.height * 0.06)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    // Over the device where they meet.
                    SimulatorControls(simulator: link.connected)
                        .padding(proxy.size.height * 0.03)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .transition(.opacity)
                }
            }
        }
    }
}

/// The buttons that move the simulator's device, together at the bottom
/// right: for a device that folds, three that fold it closed, half open or
/// open, as the Simulator app's do, with a slider over the half-open one,
/// while the pointer is on it, that says how far; and for all, one that goes
/// home, and one that turns the device a quarter turn clockwise, as its
/// symbol shows.
private struct SimulatorControls: View {
    let simulator: ConnectedSimulator?

    /// How far half open is, in degrees.
    @State private var halfAngle = 135.0

    /// Whether the pointer is over the half-open button or its slider, each.
    @State private var isOverHalf = false
    @State private var isOverSlider = false

    /// Whether the slider is shown: it stays a moment after the pointer
    /// leaves both, so the pointer can cross the gap between them.
    @State private var showsSlider = false

    var body: some View {
        HStack(spacing: 4) {
            if let hinge = simulator?.fold?.hinge {
                foldButton("Closed", systemImage: "iphone.gen3", at: 0, isChosen: hinge == 0)
                foldButton(
                    "Half open",
                    systemImage: "book",
                    at: halfAngle,
                    isChosen: hinge > 0 && hinge < 180
                )
                .onHover { isOverHalf = $0 }
                .overlay(alignment: .bottom) {
                    slider
                        // Above the bar, with a gap.
                        .alignmentGuide(.bottom) { $0[.bottom] + 36 + 6 + 8 }
                }
                foldButton("Open", systemImage: "ipad.landscape", at: 180, isChosen: hinge == 180)
            }
            Button {
                simulator?.pressHome()
            } label: {
                label(systemImage: "house", isChosen: false)
            }
            .buttonStyle(.plain)
            .help("Home")
            .accessibilityLabel("Home")
            .disabled(simulator?.inner.surface == nil)
            Button {
                simulator?.turnClockwise()
            } label: {
                // The symbol turns counterclockwise; its mirror image does not.
                label(systemImage: "rectangle.portrait.rotate", isChosen: false)
                    .scaleEffect(x: -1)
            }
            .buttonStyle(.plain)
            .help("Turn the simulator")
            .accessibilityLabel("Turn the simulator")
            .disabled(simulator?.inner.surface == nil)
        }
        .padding(6)
        .glassEffect(.regular, in: .capsule)
        .onChange(of: isOverHalf || isOverSlider) { _, isOver in
            if isOver {
                withAnimation(.easeOut(duration: 0.15)) { showsSlider = true }
            }
        }
        .task(id: isOverHalf || isOverSlider) {
            guard !(isOverHalf || isOverSlider) else {
                return
            }
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else {
                return
            }
            withAnimation(.easeOut(duration: 0.15)) { showsSlider = false }
        }
    }

    private var slider: some View {
        Slider(value: $halfAngle, in: 90...179)
            .frame(width: 160)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .fixedSize()
            .onHover { isOverSlider = $0 }
            .opacity(showsSlider ? 1 : 0)
            .allowsHitTesting(showsSlider)
            .onChange(of: halfAngle) {
                // Followed as it is dragged, with no animation to lag it.
                simulator?.open(to: halfAngle)
            }
    }

    private func foldButton(_ title: String, systemImage: String, at angle: Double, isChosen: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: SimulatorDeviceView.foldDuration)) {
                simulator?.open(to: angle)
            }
        } label: {
            label(systemImage: systemImage, isChosen: isChosen)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func label(systemImage: String, isChosen: Bool) -> some View {
        Image(systemName: systemImage)
            .font(.title3)
            .frame(width: 40, height: 36)
            .background(isChosen ? Color.white.opacity(0.16) : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
    }
}
