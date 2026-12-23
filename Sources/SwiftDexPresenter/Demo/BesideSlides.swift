import SwiftUI

/// Where the slides and a demo stand beside each other.
///
/// Each has half of the viewport, whatever is shown, so that nothing the demo
/// does moves the slides.
struct BesideSlidesLayout: Equatable {
    /// The slides, in the viewport.
    let slides: CGRect

    /// The demo's column, in the viewport.
    let column: CGRect

    /// The gap around the slides and the demo, a fraction of the viewport's
    /// height.
    private static let gap: CGFloat = 0.04

    init(viewport: CGSize) {
        let gap = viewport.height * Self.gap
        let columnWidth = max(0, viewport.width / 2 - 1.5 * gap)
        column = CGRect(
            x: viewport.width - gap - columnWidth,
            y: gap,
            width: columnWidth,
            height: max(0, viewport.height - 2 * gap)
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
}

/// A talk's slides with a demo beside them while it is shown.
///
/// The slides draw back as under a camera, and the demo comes in from the
/// right at its own size into the space they leave. The space is the same for
/// as long as the demo is shown: what the demo does in it is its own.
struct BesideSlides<Slides: View, Shown: View, Controls: View>: View {
    let isPresented: Bool

    @ViewBuilder let slides: Slides

    /// The demo, which is given its half to draw in.
    @ViewBuilder let demo: Shown

    /// The demo's buttons, which come in with it at the bottom right.
    @ViewBuilder let controls: Controls

    var body: some View {
        GeometryReader { proxy in
            BesideSlidesFrame(
                viewport: proxy.size,
                progress: isPresented ? 1 : 0,
                slides: slides,
                demo: demo
            )
        }
        .overlay {
            GeometryReader { proxy in
                ZStack {
                    if isPresented {
                        controls
                            .padding(proxy.size.height * 0.03)
                            // By its own width, from just past the edge.
                            .transition(.move(edge: .trailing))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        // As a slide's camera moves; the buttons come in with the demo.
        .animation(.spring(), value: isPresented)
        .background(.black)
        .clipped()
    }
}

/// The slides and the demo in one frame of their coming together.
private struct BesideSlidesFrame<Slides: View, Shown: View>: View, @MainActor Animatable {
    let viewport: CGSize

    /// How far the demo has come in: 0 away, 1 beside the slides.
    var progress: Double
    let slides: Slides
    let demo: Shown

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let layout = BesideSlidesLayout(viewport: viewport)
        ZStack(alignment: .topLeading) {
            // Not laid out at all while it is away.
            if progress > 0.001 {
                demo
                    // Already where it is in this frame. Only its place is
                    // held so: the demo is left its animations, which are its
                    // own, as the slides are theirs.
                    .transaction {
                        $0.animation = nil
                    } body: {
                        $0
                            .frame(width: layout.column.width, height: layout.column.height)
                            .position(
                                x: layout.column.midX + (viewport.width - layout.column.minX) * (1 - progress),
                                y: layout.column.midY
                            )
                    }
                    .transition(.identity)
            }
            // In front, so that the demo's shadow does not fall on them.
            slides
                .frame(width: viewport.width, height: viewport.height)
                // The camera moves only what is drawn: the slides are still
                // laid out over the whole stage, and would take the clicks
                // on the demo.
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
