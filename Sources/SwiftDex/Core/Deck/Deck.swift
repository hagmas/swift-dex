import Foundation

/// Initialize a `DeckView` with an instance of a type conforming to this protocol to display a Deck.
@MainActor
public protocol Deck {
    associatedtype FlowType: Flow
    /// What the deck is called: the title of the windows it is shown in, and
    /// the start of the names of the files it is exported to.
    var title: String { get }
    var flow: FlowType { get }
    static var deckStyle: DeckStyle.Type { get }
}

public extension Deck {
    static var deckStyle: DeckStyle.Type {
        DefaultDeckStyle.self
    }
}
