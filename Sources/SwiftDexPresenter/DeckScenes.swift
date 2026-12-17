import SwiftDex
import SwiftUI

/// A deck in windows of its own: its preview, and, while it is played, the
/// talk and the presenter's console.
///
/// Each window has one part. The preview window, open at launch, shows every
/// slide in a list, the one chosen played a click at a time, and its notes.
/// Its play button starts the talk at that slide: the preview window closes,
/// and the presentation window opens where it was, the slides alone, its
/// title bar hidden until the pointer comes up to it, ready to be shared as it
/// is. The console window opens beside it, with the slide's notes, the next
/// slide and the talk's clock, and either window steps the talk. The stop
/// button, Escape once nothing else is there to undo, or closing the
/// presentation window ends it, and the preview window opens again where the
/// presentation window was.
///
/// ```swift
/// @main
/// struct MyApp: App {
///     var body: some Scene {
///         DeckScenes(deck: MyDeck())
///     }
/// }
/// ```
///
/// The preview window opens at every launch: it is not restored as it was at
/// the last quit, which with window restoration on would open nothing.
public struct DeckScenes<D: Deck>: Scene {
    @State private var session: DeckSession<D>
    @State private var frame = SharedFrame()

    /// Opens the given deck.
    ///
    /// - Parameter deck: The deck to preview and play.
    @MainActor
    public init(deck: D) {
        self._session = State(initialValue: DeckSession(deck: deck))
    }

    /// The preview window, the presentation window and the console window.
    public var body: some Scene {
        Window(session.controller.title, id: DeckWindow.preview.rawValue) {
            PreviewView(session: session)
                .sharesFrame(frame)
                .followsTalk(session)
        }
        .defaultSize(width: 1100, height: 700)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)

        Window("\(session.controller.title) – Presentation", id: DeckWindow.presentation.rawValue) {
            Group {
                if let talk = session.talk {
                    @Bindable var talk = talk
                    PresentationView(controller: session.controller, isOverviewPresented: $talk.isOverviewPresented) {
                        session.end()
                    }
                    .hoverTitleBar()
                    // Closing the window ends the talk.
                    .onDisappear {
                        session.end()
                    }
                }
            }
            .sharesFrame(frame)
            .followsTalk(session)
        }
        .defaultSize(width: 1100, height: 700)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Console", id: DeckWindow.console.rawValue) {
            Group {
                if let talk = session.talk {
                    @Bindable var talk = talk
                    ConsoleView(
                        controller: session.controller,
                        isOverviewPresented: $talk.isOverviewPresented,
                        startedAt: $talk.startedAt
                    ) {
                        session.end()
                    }
                }
            }
            // Outside what the talk shows, so it is still there to see the
            // talk end.
            .followsTalk(session)
        }
        .defaultSize(width: 820, height: 480)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

/// The windows `DeckScenes` opens, by the identifiers `openWindow` takes.
public enum DeckWindow: String, Sendable {
    /// The preview window, open while the deck is not being played.
    case preview = "swiftdex.preview"

    /// The presentation window: the talk, the slides alone, open while it is
    /// played.
    case presentation = "swiftdex.presentation"

    /// The console window, the presenter's own, open while the talk is played.
    case console = "swiftdex.console"
}

extension View {
    /// Opens the talk's windows when a talk starts and the preview window when
    /// it ends, closing the others.
    ///
    /// Every window of the deck follows the talk, since whichever one is open
    /// may be the one that sees it start or end: the preview window is closed
    /// while a talk plays. Opening an open window and closing a closed one do
    /// nothing, so it does not matter that more than one window answers.
    fileprivate func followsTalk<D: Deck>(_ session: DeckSession<D>) -> some View {
        modifier(FollowsTalk(session: session))
    }

    /// Opens the window where the last window sharing `frame` was last put,
    /// so the presentation window takes the preview window's place, and the
    /// preview window the presentation window's.
    fileprivate func sharesFrame(_ frame: SharedFrame) -> some View {
        modifier(SharesFrame(frame: frame))
    }
}

private struct FollowsTalk<D: Deck>: ViewModifier {
    let session: DeckSession<D>

    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    func body(content: Content) -> some View {
        content
            .onChange(of: session.isPlaying) { _, isPlaying in
                if isPlaying {
                    openWindow(id: DeckWindow.presentation.rawValue)
                    openWindow(id: DeckWindow.console.rawValue)
                    dismissWindow(id: DeckWindow.preview.rawValue)
                }
                else {
                    openWindow(id: DeckWindow.preview.rawValue)
                    dismissWindow(id: DeckWindow.presentation.rawValue)
                    dismissWindow(id: DeckWindow.console.rawValue)
                }
            }
    }
}

/// Where the last window that shares it was last moved or sized to.
@MainActor
private final class SharedFrame {
    var frame: NSRect?
}

private struct SharesFrame: ViewModifier {
    let frame: SharedFrame
    @State private var window = WeakWindow()

    func body(content: Content) -> some View {
        content
            .onWindow { newWindow in
                window.window = newWindow
                takeSharedFrame()
            }
            // SwiftUI may show the window it showed before, the view still in
            // it, so it is taken on appearing too.
            .onAppear {
                takeSharedFrame()
            }
            // Followed as the window moves and is sized rather than read as it
            // goes: SwiftUI orders a dismissed window out without closing it.
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMoveNotification)) {
                record($0)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) {
                record($0)
            }
    }

    private func takeSharedFrame() {
        // After SwiftUI has placed the window.
        DispatchQueue.main.async {
            guard let current = window.window, let shared = frame.frame, current.frame != shared else {
                return
            }
            current.setFrame(shared, display: true)
        }
    }

    private func record(_ notification: Notification) {
        guard let moved = notification.object as? NSWindow, moved === window.window, moved.isVisible else {
            return
        }
        frame.frame = moved.frame
    }
}
