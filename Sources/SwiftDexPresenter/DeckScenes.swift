import SwiftDex
import SwiftUI

/// A deck presented in two windows: one for the audience, and one for the
/// presenter.
///
/// Both windows show the same talk: a click or a key in either steps it, and
/// the other follows. The audience window is a `PresentationView`; the
/// presenter window is `PresenterView`.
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
/// Both windows open at every launch: they are not restored as they were at
/// the last quit, which with window restoration on would open neither. Either
/// window can be closed and opened again from the Window menu. The talk
/// lives here, not in a window, so closing one loses nothing: the slide and
/// click it is on, and what its slide holds, such as a video playing.
public struct DeckScenes<D: Deck>: Scene {
    @State private var controller: DeckController<D>

    /// Presents the given deck in two windows.
    ///
    /// - Parameter deck: The deck to present.
    @MainActor
    public init(deck: D) {
        self._controller = State(initialValue: DeckController(deck: deck))
    }

    /// The audience window and the presenter window.
    public var body: some Scene {
        Window("Presentation", id: DeckWindow.presentation.rawValue) {
            PresentationView(controller: controller)
        }
        .defaultSize(width: 960, height: 540)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)

        Window("Presenter", id: DeckWindow.presenter.rawValue) {
            PresenterView(controller: controller)
        }
        .defaultSize(width: 640, height: 480)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
    }
}

/// The windows `DeckScenes` opens, by the identifiers `openWindow` takes.
public enum DeckWindow: String, Sendable {
    /// The window the audience sees.
    case presentation = "swiftdex.presentation"

    /// The presenter's own window.
    case presenter = "swiftdex.presenter"
}
