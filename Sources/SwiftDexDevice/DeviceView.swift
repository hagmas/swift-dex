import AppKit
import SwiftUI

/// A device's screen, live, in the device drawn around it, taking clicks
/// and drags as touches, and turned as the device is.
///
/// The picture the device draws stays upright however the device is
/// turned, with the interface drawn turned in it. So the device and its
/// screen are turned together, as one, the way the device is held: an app
/// that turns with it stands upright, and one that does not lies on its side.
/// The turn is animated. A device that
/// folds is turned so that the screen it is used by, as it is folded,
/// stands upright.
///
/// It draws the device in the space it is given, whatever that is: as large
/// as fits there, for the way up it is. Folding does not change its size, so
/// a closed device is drawn as large as its half is when it is open.
///
/// It shows one device for as long as it lives: another is shown in a view
/// of its own.
package struct DeviceView: View {
    /// The device connected, or `nil` while there is none.
    let device: (any ConnectedDevice)?

    /// Whether one is being connected to.
    let isConnecting: Bool

    /// What the device is called while there is none, such as "simulator".
    let kind: String

    /// Whose device is drawn while there is none.
    let make: DeviceMake

    /// How long the device takes to turn.
    static let turnDuration = 0.45

    /// How long a device that folds takes to fold or open.
    static let foldDuration = 0.6

    package init(_ device: (any ConnectedDevice)?, isConnecting: Bool, kind: String, make: DeviceMake = .apple) {
        self.device = device
        self.make = make
        self.isConnecting = isConnecting
        self.kind = kind
    }

    package var body: some View {
        CountedTurns(quarterTurns: device?.quarterTurns ?? 0) { turns in
            drawn(turns: turns)
        }
    }

    private func drawn(turns: Int) -> some View {
        let frame = device?.frame ?? .empty(make)
        return GeometryReader { proxy in
            let width = frame.screenWidth(fitting: proxy.size, quarterTurns: turns)
            ZStack {
                DrawnDevice(
                    device: device,
                    geometry: DeviceGeometry(
                        frame: frame,
                        screenWidth: width,
                        turns: Double(turns),
                        hinge: device?.hinge ?? 180
                    ),
                    widest: proxy.size.width
                )
                if device?.frame == nil {
                    DeviceNotice(isMissing: device == nil && !isConnecting, kind: kind)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(.easeInOut(duration: Self.turnDuration), value: turns)
    }
}

/// Says that no device is shown yet, over the empty one, until one is.
struct DeviceNotice: View {
    /// Whether there is none, nor one being connected to.
    let isMissing: Bool

    /// What the device is called.
    let kind: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone.slash")
                .font(.largeTitle)
            Text(isMissing ? "No \(kind) connected" : "Connecting…")
        }
        .foregroundStyle(.secondary)
        .environment(\.colorScheme, .dark)
    }
}

extension DeviceFrame {
    /// The device drawn while there is none: a phone.
    static func empty(_ make: DeviceMake) -> DeviceFrame {
        DeviceFrame(
            family: .phone,
            screenSize: CGSize(width: 1206, height: 2622),
            cornerRadiusFraction: make == .android ? 0.093 : 0.15,
            make: make
        )
    }
}

/// Counts a device's quarter turns on from the last, rather than taking them
/// round to four, so that a turn is always animated the short way round.
struct CountedTurns<Content: View>: View {
    /// The quarter turns, clockwise, the device is turned, from 0 to 3.
    let quarterTurns: Int

    /// What is shown for the turns counted so far.
    @ViewBuilder let content: (Int) -> Content

    @State private var turns = 0

    var body: some View {
        content(turns)
            .onChange(of: quarterTurns, initial: true) { old, new in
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
}

/// How the device is drawn, in the middle of the view showing it.
struct DeviceGeometry: Equatable {
    /// The device's shape.
    let frame: DeviceFrame

    /// The screen's width as it stands upright, which every other measure
    /// follows.
    var screenWidth: CGFloat

    /// The quarter turns, clockwise, it is shown turned, counted on from the
    /// last, as `DeviceView` counts them: a fraction of one part way
    /// through a turn.
    var turns: Double

    /// How far a device that folds is open, in degrees: 0 closed, 180 flat.
    var hinge: Double

    /// The same, drawn smaller if the device is wider than the given width as
    /// it is turned and folded.
    func narrowed(to widest: CGFloat) -> DeviceGeometry {
        var narrowed = self
        narrowed.screenWidth = min(screenWidth, max(0, widest / frame.width(turns: turns, hinge: hinge)))
        return narrowed
    }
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
    let device: (any ConnectedDevice)?

    var geometry: DeviceGeometry

    /// How wide the device may be: part way through a turn, corner to corner,
    /// it is drawn smaller where it would be wider, so as not to reach over
    /// what is beside it.
    let widest: CGFloat

    var body: some View {
        DeviceRepresentable(device: device, geometry: geometry.narrowed(to: widest))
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
private struct DeviceRepresentable: NSViewRepresentable {
    let device: (any ConnectedDevice)?

    let geometry: DeviceGeometry

    func makeNSView(context: Context) -> DeviceLayerView {
        let view = DeviceLayerView(device)
        view.show(geometry)
        return view
    }

    func updateNSView(_ view: DeviceLayerView, context: Context) {
        view.show(geometry)
    }
}
