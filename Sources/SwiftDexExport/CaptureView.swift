import AppKit
import SwiftDex
import SwiftUI

/// The slide, drawn as big as the movie will be, recording itself with
/// `settings` as soon as it is on screen.
///
/// It is the window that is recorded, so the window shows nothing else.
struct CaptureView<D: Deck>: View {
    let settings: ExportSettings
    let report: @MainActor (ExportReport) -> Void
    /// Called once recording is over, with whether everything was written.
    let done: @MainActor (Bool) -> Void

    @State private var controller: DeckController<D>
    @State private var slide: NSView?

    init(
        deck: D,
        settings: ExportSettings,
        report: @escaping @MainActor (ExportReport) -> Void,
        done: @escaping @MainActor (Bool) -> Void
    ) {
        self.settings = settings
        self.report = report
        self.done = done
        let first = settings.runs.first.map { $0.lowerBound - 1 } ?? 0
        _controller = State(initialValue: DeckController(deck: deck, slideNumber: first))
    }

    var body: some View {
        // Read here, not in the task: the task started while there is no window
        // may only get to run once there is one. It would start to record, and
        // be cancelled by the task for the window.
        let window = slide?.window
        DeckView(controller: controller)
            .frame(width: slideSize.width, height: slideSize.height)
            // What is past the edges of the movie, a pixel or two at most, is
            // cut off.
            .frame(width: points.width, height: points.height)
            .clipped()
            .background(ViewReader(view: $slide))
            // Room around the slide for the window's rounded corners, which
            // would otherwise cut into the slide's.
            .padding(Self.margin)
            .task(id: window) {
                guard let slide, let window else {
                    return
                }
                NSApp.activate()
                if settings.format != .pdf {
                    // Over other apps' windows: started from a script, the app
                    // is not let to the front, and a window that is covered
                    // stops its `TimelineView`s and shaders.
                    window.level = .floating
                    window.orderFrontRegardless()
                }
                let recorder = Recorder(controller: controller, slide: slide, settings: settings, report: report)
                done(await recorder.run())
            }
    }

    private static var margin: CGFloat {
        24
    }

    /// The movie's size, in pixels.
    private var pixels: (width: Int, height: Int) {
        Recorder<D>.movieSize(width: settings.width)
    }

    /// The movie's size in the points of this screen, so that the window
    /// holds as many pixels as the movie does: half as many points on a
    /// Retina screen.
    private var points: CGSize {
        let scale = slide?.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        return CGSize(width: CGFloat(pixels.width) / scale, height: CGFloat(pixels.height) / scale)
    }

    /// The size the slide is drawn at, which covers the movie.
    private var slideSize: CGSize {
        Recorder<D>.slideSize(covering: points)
    }
}

/// Hands over a view of AppKit's just as big as the view it is the
/// background of, once it is in a window: to say where in the window that
/// view is.
private struct ViewReader: NSViewRepresentable {
    @Binding var view: NSView?

    func makeNSView(context: Context) -> NSView {
        ReportingView { view = $0 }
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ReportingView: NSView {
        let report: (NSView?) -> Void

        init(report: @escaping (NSView?) -> Void) {
            self.report = report
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let view = window == nil ? nil : self
            DispatchQueue.main.async { [report] in
                report(view)
            }
        }
    }
}
