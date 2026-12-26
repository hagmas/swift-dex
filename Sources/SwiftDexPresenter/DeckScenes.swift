import SwiftDex
import SwiftUI

/// A deck in windows of its own: its preview, and, while it is played, the
/// talk and the presenter's console.
///
/// Each window has one part. The preview window, open at launch, shows every
/// slide in a list, the one chosen played a click at a time, and its notes.
/// Its play button starts the talk at that slide: the preview window closes,
/// and the presentation window opens, the slides alone, its title bar hidden
/// until the pointer comes up to it, ready to be shared as it is. The console window opens beside it, with the slide's notes, the next
/// slide and the talk's clock, and either window steps the talk. The stop
/// button, Escape once nothing else is there to undo, or closing the
/// presentation window ends it, and the preview window opens again. A fourth,
/// the key bindings window, opened from the preview, says what each key does in
/// the talk, and is where the number keys are bound to the demos to show.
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

    /// Opens the given deck.
    ///
    /// - Parameters:
    ///   - deck: The deck to preview and play.
    ///   - demos: Where the demos are found that can be shown in the talk,
    ///     such as `.simulators` of `SwiftDexSimulator`. They are bound to the
    ///     number keys in the key bindings window, opened from the preview
    ///     window.
    @MainActor
    public init(deck: D, demos: [any DemoSource] = []) {
        NSApplication.becomeRegularIfUnbundled()
        self._session = State(initialValue: DeckSession(deck: deck, sources: demos))
    }

    /// The preview window, the presentation window and the console window.
    public var body: some Scene {
        Window(session.controller.title, id: DeckWindow.preview.rawValue) {
            PreviewView(session: session)
                .followsTalk(session)
        }
        .defaultSize(width: 1100, height: 700)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)

        Window("\(session.controller.title) – Presentation", id: DeckWindow.presentation.rawValue) {
            Group {
                if let talk = session.talk {
                    PresentationView(controller: session.controller, talk: talk) {
                        session.end()
                    }
                    .hoverTitleBar()
                    // Lets go of a demo that is gone during the talk.
                    .task {
                        await session.demos.watch()
                    }
                    // Closing the window ends the talk.
                    .onDisappear {
                        session.end()
                    }
                }
            }
            .followsTalk(session)
        }
        .defaultSize(width: 1100, height: 700)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Console", id: DeckWindow.console.rawValue) {
            Group {
                if let talk = session.talk {
                    ConsoleView(controller: session.controller, talk: talk) {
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

        Window("Key Bindings", id: DeckWindow.keyBindings.rawValue) {
            KeyBindingsView(stand: session.demos)
        }
        .defaultSize(width: 460, height: 640)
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

    /// The key bindings window: what each key does in a talk, and the demos
    /// shown with the number keys. Opened from the preview window, and closed
    /// when the talk starts.
    case keyBindings = "swiftdex.keyBindings"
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
                    dismissWindow(id: DeckWindow.keyBindings.rawValue)
                }
                else {
                    openWindow(id: DeckWindow.preview.rawValue)
                    dismissWindow(id: DeckWindow.presentation.rawValue)
                    dismissWindow(id: DeckWindow.console.rawValue)
                }
            }
    }
}
