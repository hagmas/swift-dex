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
/// Presented with a deck, it keeps its overview itself. Presented with a
/// controller, the overview is the caller's, as a binding, so that every
/// window of one talk opens it together; without one there is no overview.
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

    @State private var ownedController: DeckController<D>?

    /// The caller's overview, if it gives one; `nil` for the view's own, when
    /// it owns its controller, or for none.
    private let externalOverview: Binding<Bool>?
    @State private var ownedOverview = false

    /// What Escape does once nothing in the talk is left for it to undo.
    private var onEnd: (() -> Void)?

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
        self.externalOverview = nil
    }

    /// Presents the deck the given controller drives.
    ///
    /// - Parameters:
    ///   - controller: The presentation state to observe and drive.
    ///   - isOverviewPresented: Whether the grid overview is open. Without it
    ///     there is none, and G does nothing.
    public init(controller: DeckController<D>, isOverviewPresented: Binding<Bool>? = nil) {
        self.externalController = controller
        self._ownedController = State(initialValue: nil)
        self.externalOverview = isOverviewPresented
    }

    /// Presents the deck the given controller drives, ended by Escape.
    ///
    /// - Parameters:
    ///   - controller: The presentation state to observe and drive.
    ///   - isOverviewPresented: Whether the grid overview is open, if there is
    ///     one.
    ///   - onEnd: Called for Escape when a moved camera and the overview have
    ///     had theirs, and nothing is being typed in.
    init(
        controller: DeckController<D>,
        isOverviewPresented: Binding<Bool>?,
        onEnd: @escaping () -> Void
    ) {
        self.init(controller: controller, isOverviewPresented: isOverviewPresented)
        self.onEnd = onEnd
    }

    /// The overview: the caller's, the view's own, or none.
    private var overview: Binding<Bool>? {
        if let externalOverview {
            return externalOverview
        }
        return externalController == nil ? $ownedOverview : nil
    }

    /// The deck, with a click and the keys to step through it.
    public var body: some View {
        DeckView(controller: controller, isOverviewPresented: overview ?? .constant(false))
            // The grid is clicked to pick a slide, not to step the talk.
            .halfTap(isEnabled: overview?.wrappedValue != true) {
                controller.backward()
            } onRight: {
                controller.forward()
            }
            .deckKeys(controller, isOverviewPresented: overview, onExit: onEnd)
    }
}
