import SwiftUI

/// How a device rests, as far as the room it needs goes.
struct SideBySidePose: Equatable {
    /// Whether it lies on its side.
    var isSideways: Bool

    /// Whether a device that folds is closed.
    ///
    /// Half open it is given the room it has open.
    var isClosed: Bool

    init(quarterTurns: Int, hinge: Double) {
        isSideways = !quarterTurns.isMultiple(of: 2)
        isClosed = hinge < 90
    }
}

/// Where the slides and the device stand beside each other.
///
/// The device has a column at the right, as wide as it needs to be as tall
/// as fits, but no more than the right half of the viewport. The slides have
/// the rest, as large as fits, so they are never less than half. However the
/// device is turned or folded, part way through it too, it is drawn to stay
/// in its column, so it is never over the slides.
struct SideBySideLayout: Equatable {
    /// The slides, in the viewport.
    let slides: CGRect

    /// The device's column, in the viewport, with the device in its middle.
    let column: CGRect

    /// The width of the device's screen, upright.
    let screenWidth: CGFloat

    /// The gap around the slides and the device, a fraction of the
    /// viewport's height.
    private static let gap: CGFloat = 0.04

    /// Lays a device out as it is turned and folded.
    ///
    /// - Parameters:
    ///   - viewport: The size of the whole stage.
    ///   - frame: The device's shape.
    ///   - columnWidth: The width of its column.
    ///   - turns: The quarter turns the device is turned: a fraction of one
    ///     part way through a turn.
    ///   - hinge: How far a device that folds is open, in degrees.
    init(viewport: CGSize, frame: DeviceFrame, columnWidth: CGFloat, turns: Double, hinge: Double) {
        let gap = viewport.height * Self.gap
        column = CGRect(
            x: viewport.width - gap - columnWidth,
            y: gap,
            width: columnWidth,
            height: max(0, viewport.height - 2 * gap)
        )
        screenWidth = Self.scale(
            fitting: Self.footprint(of: frame, turns: turns, hinge: hinge),
            in: column.size
        )
        let slidesWidth = max(1, column.minX - 2 * gap)
        let slidesHeight = viewport.width > 0 ? slidesWidth * viewport.height / viewport.width : 1
        slides = CGRect(
            x: gap,
            y: (viewport.height - slidesHeight) / 2,
            width: slidesWidth,
            height: slidesHeight
        )
    }

    /// How wide a column the device needs to rest in the given pose.
    static func columnWidth(for pose: SideBySidePose, frame: DeviceFrame, viewport: CGSize) -> CGFloat {
        let gap = viewport.height * Self.gap
        let most = CGSize(
            width: max(0, viewport.width / 2 - 1.5 * gap),
            height: max(0, viewport.height - 2 * gap)
        )
        let footprint = footprint(of: frame, turns: pose.isSideways ? 1 : 0, hinge: pose.isClosed ? 0 : 180)
        return footprint.width * scale(fitting: footprint, in: most)
    }

    /// The size of the box around the device as it is turned and folded, for
    /// a screen one wide.
    static func footprint(of frame: DeviceFrame, turns: Double, hinge: Double) -> CGSize {
        var size = frame.uprightSize
        if frame.cover != nil {
            let looks = DeviceLayers.apparentSize(hinge: hinge)
            size.width *= looks.width
            size.height *= looks.height
        }
        let angle = turns * .pi / 2
        let across = abs(cos(angle))
        let along = abs(sin(angle))
        return CGSize(
            width: size.width * across + size.height * along,
            height: size.width * along + size.height * across
        )
    }

    private static func scale(fitting size: CGSize, in room: CGSize) -> CGFloat {
        max(0, min(room.width / size.width, room.height / size.height))
    }
}

/// A talk's slides with the simulator beside them while it is shown.
///
/// The slides draw back as under a camera, and the device comes in from the
/// right at its own size into the space they leave.
///
/// A turn or a fold is made in two steps, so that the slides and the device
/// never move against each other: first both are resized to where they will
/// be, the device as it still is, and then the device turns or folds in the
/// room made for it. The device is told only then, since its interface turns
/// as soon as it is.
struct SideBySide<Slides: View>: View {
    let link: SimulatorLink?
    let isPresented: Bool
    @ViewBuilder let slides: Slides

    /// How long a move waits for room to be made: until the spring it is
    /// made on, a slide's camera's, has all but settled.
    private static var roomDuration: Double { 0.5 }

    /// The pose room is made for, from before the device is told to take it
    /// until it has.
    @State private var awaited: SideBySidePose?

    /// The last move asked for, which the next waits for.
    @State private var move: Task<Void, Never>?

    var body: some View {
        let simulator = link?.connected
        let hinge = simulator?.fold?.hinge ?? 180
        let frame = DeviceFrame(of: simulator)
        CountedTurns(quarterTurns: simulator?.quarterTurns ?? 0) { turns in
            let pose = awaited ?? SideBySidePose(quarterTurns: turns, hinge: hinge)
            GeometryReader { proxy in
                SideBySideFrame(
                    simulator: simulator,
                    isConnecting: link?.device != nil,
                    viewport: proxy.size,
                    progress: isPresented ? 1 : 0,
                    turns: Double(turns),
                    hinge: hinge,
                    columnWidth: SideBySideLayout.columnWidth(for: pose, frame: frame, viewport: proxy.size),
                    slides: slides
                )
            }
            .animation(.easeInOut(duration: SimulatorDeviceView.turnDuration), value: turns)
            .animation(.spring(), value: pose)
        }
        .overlay {
            GeometryReader { proxy in
                ZStack {
                    if isPresented, let link {
                        SimulatorControls(simulator: link.connected, perform: perform)
                            .padding(proxy.size.height * 0.03)
                            // By its own width, from just past the edge.
                            .transition(.move(edge: .trailing))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        // As a slide's camera moves; the buttons come in with the device.
        .animation(.spring(), value: isPresented)
        .background(.black)
        .clipped()
    }

    /// Makes room for a move, if it needs another, and then makes the move.
    private func perform(_ next: SimulatorMove, on simulator: ConnectedSimulator) {
        let last = move
        move = Task {
            await last?.value
            let now = SideBySidePose(quarterTurns: simulator.quarterTurns, hinge: simulator.fold?.hinge ?? 180)
            let then = next.pose(from: now)
            if then != now {
                awaited = then
                try? await Task.sleep(for: .seconds(Self.roomDuration))
            }
            next.perform(on: simulator)
            try? await Task.sleep(for: .seconds(next.duration))
            // By now the device is as awaited. If it did not do as it was
            // told, the room goes back to what it needs.
            awaited = nil
        }
    }
}

extension SimulatorMove {
    /// How the device rests after the move.
    func pose(from pose: SideBySidePose) -> SideBySidePose {
        var pose = pose
        switch self {
        case .turn: pose.isSideways.toggle()
        case .fold(let degrees): pose.isClosed = degrees < 90
        }
        return pose
    }
}

/// The slides and the device in one frame of their coming together, of room
/// being made, of a turn or of a fold.
///
/// Laid out again every frame, so that the device stays in its column all the
/// way through.
private struct SideBySideFrame<Slides: View>: View, @MainActor Animatable {
    let simulator: ConnectedSimulator?
    let isConnecting: Bool
    let viewport: CGSize

    /// How far the device has come in: 0 away, 1 beside the slides.
    var progress: Double
    var turns: Double
    var hinge: Double
    var columnWidth: CGFloat
    let slides: Slides

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, CGFloat>> {
        get { AnimatablePair(AnimatablePair(progress, turns), AnimatablePair(hinge, columnWidth)) }
        set {
            progress = newValue.first.first
            turns = newValue.first.second
            hinge = newValue.second.first
            columnWidth = newValue.second.second
        }
    }

    var body: some View {
        let frame = DeviceFrame(of: simulator)
        let layout = SideBySideLayout(
            viewport: viewport,
            frame: frame,
            columnWidth: columnWidth,
            turns: turns,
            hinge: hinge
        )
        ZStack(alignment: .topLeading) {
            // Not laid out at all while it is away.
            if progress > 0.001 {
                ZStack {
                    DrawnDevice(
                        simulator: simulator,
                        geometry: SimulatorDeviceGeometry(
                            frame: frame,
                            screenWidth: layout.screenWidth,
                            turns: turns,
                            hinge: hinge
                        )
                    )
                    // Made again for another simulator, since its layers are
                    // its simulator's for good.
                    .id(simulator.map(ObjectIdentifier.init))
                    SimulatorNotice(simulator: simulator, isConnecting: isConnecting)
                }
                .frame(width: layout.column.width, height: layout.column.height)
                .position(
                    x: layout.column.midX + (viewport.width - layout.column.minX) * (1 - progress),
                    y: layout.column.midY
                )
                .transition(.identity)
                // Already where it is in this frame. The slides are left
                // their animations, which are their own.
                .transaction { $0.animation = nil }
            }
            // In front, so that the device's shadow does not fall on them.
            slides
                .frame(width: viewport.width, height: viewport.height)
                // The camera moves only what is drawn: the slides are still
                // laid out over the whole stage, and would take the clicks
                // on the device.
                .allowsHitTesting(progress < 0.5)
                .modifier(CameraOver(rect: camera(for: layout.slides), viewport: viewport).ignoredByLayout())
        }
        .frame(width: viewport.width, height: viewport.height)
    }

    /// The part of the stage a camera over the slides shows for them to be
    /// at the given place, drawn back from all of them by `progress`.
    private func camera(for place: CGRect) -> CGRect {
        let zoom = viewport.width / place.width
        let away = CGRect(
            x: -place.minX * zoom,
            y: -place.minY * zoom,
            width: viewport.width * zoom,
            height: viewport.height * zoom
        )
        func between(_ start: CGFloat, _ end: CGFloat) -> CGFloat { start + (end - start) * progress }
        return CGRect(
            x: between(0, away.minX),
            y: between(0, away.minY),
            width: between(viewport.width, away.width),
            height: between(viewport.height, away.height)
        )
    }
}

/// Maps a rectangle of the stage onto the viewport, as a slide's camera does
/// (`CameraEffect` in SwiftDex).
private struct CameraOver: GeometryEffect {
    let rect: CGRect
    let viewport: CGSize

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard rect.width > 0, rect.height > 0 else {
            return ProjectionTransform()
        }
        let scale = min(viewport.width / rect.width, viewport.height / rect.height)
        return ProjectionTransform(
            CGAffineTransform.identity
                .translatedBy(x: viewport.width / 2, y: viewport.height / 2)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -rect.midX, y: -rect.midY)
        )
    }
}
