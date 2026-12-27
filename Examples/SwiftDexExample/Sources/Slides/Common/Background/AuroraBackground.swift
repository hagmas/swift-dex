import QuartzCore
import SwiftDex
import SwiftUI

/// Ribbons of light folding slowly in the dark, along the bottom of the
/// slides, whose colours change as the deck goes on.
struct AuroraBackground: View {
    @Environment(\.isStaticRendering) private var isStaticRendering

    /// How far through the deck it is, from 0 to 1.
    let progress: Double

    /// The moment it starts from, and the one it is drawn at standing still.
    private static let startTime = 40.0
    private static let launch = Date.now

    var body: some View {
        if isStaticRendering {
            if let image = AuroraRenderer.shared?.image(time: Self.startTime, progress: progress) {
                Image(decorative: image, scale: 1)
                    .resizable()
            }
        }
        else {
            // Slow enough that more frames a second would not be seen.
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                AuroraFrame(
                    progress: progress,
                    time: Self.startTime + context.date.timeIntervalSince(Self.launch)
                )
            }
            // Slower than the slides: the light is still changing once the
            // new slide has come to rest.
            .animation(.smooth(duration: 2), value: progress)
        }
    }
}

/// The aurora at a moment. `Animatable`, so that it is drawn at every step from
/// one slide's place in the deck to the next.
private struct AuroraFrame: View, @MainActor Animatable {
    var progress: Double
    let time: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        AuroraSurface(progress: progress, time: time)
    }
}

private struct AuroraSurface: NSViewRepresentable {
    let progress: Double
    let time: Double

    func makeNSView(context: Context) -> AuroraNSView {
        AuroraNSView()
    }

    func updateNSView(_ view: AuroraNSView, context: Context) {
        view.draw(time: time, progress: progress)
    }
}

private final class AuroraNSView: NSView {
    private let metalLayer = CAMetalLayer()

    init() {
        super.init(frame: .zero)
        metalLayer.device = AuroraRenderer.shared?.device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.drawableSize = AuroraRenderer.size
        metalLayer.isOpaque = true
        layer = metalLayer
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Clicks are for the slides.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func draw(time: Double, progress: Double) {
        // A window that is covered or closed has no drawable to give, and
        // waiting for one would hold up the whole app.
        guard window?.occlusionState.contains(.visible) == true else {
            return
        }
        AuroraRenderer.shared?.draw(in: metalLayer, time: time, progress: progress)
    }
}
