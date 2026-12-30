import SwiftUI

/// Something in a figure that lines can connect to.
///
/// Every ``Node`` is connectable, and so is a ``Waypoint``: a line leaves and
/// arrives at one, or passes through the other. What they share is an identity
/// lines can name, and that they report where they ended up, so that the lines
/// can be drawn to them.
public protocol Connectable: FigureElement {
    /// The identity lines refer to.
    var id: NodeID { get }
}
