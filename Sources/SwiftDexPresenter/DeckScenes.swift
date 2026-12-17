import SwiftDex
import SwiftUI

/// A deck in a window of its own, previewed until it is played.
///
/// The deck's window opens on its preview: every slide in a list, the one
/// chosen played a click at a time, and its notes. The play button starts the
/// talk at that slide. Played in this window, the talk takes the window's
/// place, its title bar hidden until the pointer comes up to it, ready to be
/// shared as it is, and the console's window opens beside
/// it with the slide's notes, the two stepping the same talk. The stop button,
/// or Escape once nothing else is there to undo, ends it, and the window is
/// the preview again.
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
/// The deck's window opens at every launch: it is not restored as it was at
/// the last quit, which with window restoration on would open nothing.
public struct DeckScenes<D: Deck>: Scene {
    @State private var session: DeckSession<D>

    /// Opens the given deck.
    ///
    /// - Parameter deck: The deck to preview and play.
    @MainActor
    public init(deck: D) {
        self._session = State(initialValue: DeckSession(deck: deck))
    }

    /// The deck's window and the console's.
    public var body: some Scene {
        Window(session.controller.title, id: DeckWindow.deck.rawValue) {
            DeckWindowContent(session: session)
        }
        .defaultSize(width: 1100, height: 700)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)

        Window("Console", id: DeckWindow.console.rawValue) {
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
            else {
                ConsoleView(controller: session.controller)
            }
        }
        .defaultSize(width: 820, height: 480)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

/// The windows `DeckScenes` opens, by the identifiers `openWindow` takes.
public enum DeckWindow: String, Sendable {
    /// The deck's own window: its preview, and the talk when it is played in
    /// this window.
    case deck = "swiftdex.deck"

    /// The console's window, open while the talk is played.
    case console = "swiftdex.console"
}

/// The deck's window: the preview, or the talk while it is played here.
private struct DeckWindowContent<D: Deck>: View {
    let session: DeckSession<D>

    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        Group {
            if let talk = session.talk {
                @Bindable var talk = talk
                PresentationView(controller: session.controller, isOverviewPresented: $talk.isOverviewPresented) {
                    session.end()
                }
                .hoverTitleBar()
            }
            else {
                PreviewView(session: session)
            }
        }
        .onChange(of: session.isPlaying) { _, isPlaying in
            if isPlaying {
                openWindow(id: DeckWindow.console.rawValue)
            }
            else {
                dismissWindow(id: DeckWindow.console.rawValue)
            }
        }
    }
}
