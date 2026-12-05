import AppKit
import SwiftDex
import SwiftUI

/// The recorder's window: the slide, drawn as big as the movie will be.
struct RecorderView<D: Deck>: View {
    let deck: D
    let launch: Launch

    @State private var controller: DeckController
    @State private var slide: NSView?

    init(deck: D, launch: Launch) {
        self.deck = deck
        self.launch = launch
        let first = launch.settings.slides.first.map { $0 - 1 } ?? 0
        _controller = State(initialValue: DeckController(deck: deck, slideNumber: first))
    }

    var body: some View {
        DeckView(deck: deck, controller: controller)
            .frame(width: points.width, height: points.height)
            .background(ViewReader(view: $slide))
            // Room around the slide for the window's rounded corners, which
            // would otherwise cut into the slide's.
            .padding(Self.margin)
            .task(id: slide?.window) {
                guard let slide, slide.window != nil, case .record(let settings) = launch else {
                    return
                }
                NSApp.activate()
                let recorder = Recorder(deck: deck, controller: controller, slide: slide, settings: settings)
                let succeeded = await recorder.run()
                exit(succeeded ? 0 : 1)
            }
    }

    private static var margin: CGFloat {
        24
    }

    /// The movie's size, in pixels.
    private var pixels: (width: Int, height: Int) {
        Recorder<D>.movieSize(width: launch.settings.width)
    }

    /// The movie's size in the points of this screen, so that the window
    /// holds as many pixels as the movie does: half as many points on a
    /// Retina screen.
    private var points: CGSize {
        let scale = slide?.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        return CGSize(width: CGFloat(pixels.width) / scale, height: CGFloat(pixels.height) / scale)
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
