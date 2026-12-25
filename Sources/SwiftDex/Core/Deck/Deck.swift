import SwiftUI

/// Initialize a `DeckView` with an instance of a type conforming to this protocol to display a Deck.
@MainActor
public protocol Deck {
    associatedtype FlowType: Flow
    associatedtype Background: View

    /// What the deck is called: the title of the windows it is shown in, and
    /// the start of the names of the files it is exported to.
    var title: String { get }
    var flow: FlowType { get }
    static var deckStyle: DeckStyle.Type { get }

    /// What is drawn behind every slide, under the slide's own `background`.
    ///
    /// It is one view for the whole presentation: it stays where it is while
    /// slides come and go over it, and while a slide's camera moves, and is
    /// only given a new position. What it draws from the position can be
    /// animated from one slide to the next, and state it holds is kept.
    ///
    /// The slides are see-through over it, so a transition that pushes one
    /// slide over another should fade the one that leaves, too.
    ///
    /// Thumbnails and pages of a PDF are drawn with it too, one view for each,
    /// with `isStaticRendering` set in the environment. A background that
    /// moves by itself should hold still then.
    ///
    /// By default there is nothing but the deck style's `backgroundColor`.
    ///
    /// - Parameter position: Where in the deck the slide over it is.
    /// - Returns: The background.
    @ViewBuilder func background(at position: DeckPosition) -> Background
}

public extension Deck {
    static var deckStyle: DeckStyle.Type {
        DefaultDeckStyle.self
    }

    /// Default implementation of `background(at:)`: nothing.
    func background(at position: DeckPosition) -> some View {
        EmptyView()
    }
}
