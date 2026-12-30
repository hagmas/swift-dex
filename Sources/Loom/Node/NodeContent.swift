import SwiftUI

/// Something with an identity and a view: what a ``Node`` is, whatever kind
/// of drawing it is in.
///
/// A ``Node`` is one that can be placed in a ``Figure``, and is what to
/// conform to nearly always: it can be a participant of a ``SequenceDiagram``
/// as well.
///
/// It is not a view itself, and is a plain value: SwiftUI keeps no `@State`
/// for it. It may be drawn more than once — a participant is, above its
/// diagram and below — and a view in its ``body`` that keeps state of its own
/// keeps it separately in each place.
public protocol NodeContent {
    /// The view the content renders as.
    associatedtype Body: View

    /// The identity lines and messages refer to.
    var id: NodeID { get }

    /// What is shown, unframed.
    ///
    /// On the main actor, as SwiftUI's own `body` is, so that it can use any
    /// view modifier.
    @MainActor @ViewBuilder var body: Body { get }
}
