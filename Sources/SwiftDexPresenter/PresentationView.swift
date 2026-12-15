import SwiftDex
import SwiftUI

/// A deck as it is presented: `DeckView`, stepped through with a click or the
/// keys.
///
/// A click on the right half of the slide moves a click on, on the left half
/// a click back. The keys are the arrows, G to open and close the overview,
/// and Escape to close it. A slide's own views have the keys first: Escape on
/// a camera the presenter has moved puts it back.
///
/// ```swift
/// @main
/// struct MyApp: App {
///     var body: some Scene {
///         WindowGroup {
///             PresentationView(deck: MyDeck())
///         }
///     }
/// }
/// ```
public struct PresentationView<D: Deck>: View {
    // As in `DeckView`: a privately owned controller lives in @State to survive
    // the parent's body, an external one is held as a plain reference.
    private let externalController: DeckController<D>?

    /// What Escape does once nothing in the talk is left for it to undo.
    private var onEnd: (() -> Void)?
    @State private var ownedController: DeckController<D>?

    private var controller: DeckController<D> {
        // swift-format-ignore: NeverForceUnwrap
        externalController ?? ownedController!
    }

    /// Presents the given deck with a controller of its own.
    ///
    /// - Parameter deck: The deck to present.
    @MainActor
    public init(deck: D) {
        self.externalController = nil
        self._ownedController = State(initialValue: DeckController(deck: deck))
    }

    /// Presents the deck the given controller drives.
    ///
    /// - Parameter controller: The presentation state to observe and drive.
    public init(controller: DeckController<D>) {
        self.externalController = controller
        self._ownedController = State(initialValue: nil)
    }

    /// Presents the deck the given controller drives, ended by Escape.
    ///
    /// - Parameters:
    ///   - controller: The presentation state to observe and drive.
    ///   - onEnd: Called for Escape when a moved camera and the overview have
    ///     had theirs, and nothing is being typed in.
    init(controller: DeckController<D>, onEnd: @escaping () -> Void) {
        self.init(controller: controller)
        self.onEnd = onEnd
    }

    /// The deck, with a click and the keys to step through it.
    public var body: some View {
        DeckView(controller: controller)
            // The grid is clicked to pick a slide, not to step the talk.
            .halfTap(isEnabled: !controller.isOverviewPresented) {
                controller.backward()
            } onRight: {
                controller.forward()
            }
            .deckKeys(controller, onExit: onEnd)
    }
}
