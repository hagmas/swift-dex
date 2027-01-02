import SwiftUI

/// Which row of a timeline there is no room for all of is shown, and where.
///
/// ```swift
/// struct Checkout: SequenceDiagram {
///     var step: Int
///
///     var timeline: [TimelineRow] {
///         Phase("Payment") { … }.id("payment")
///         Phase("Delivery") { … }.id("delivery")
///     }
///
///     var scrollTarget: TimelineTarget? {
///         TimelineTarget(step == 1 ? "payment" : "delivery")
///     }
/// }
/// ```
public struct TimelineTarget: Sendable {
    let id: RowID
    let anchor: UnitPoint

    /// Shows the row that was given `id`.
    ///
    /// - Parameters:
    ///   - id: What the row was given with `id`.
    ///   - anchor: Which part of the row goes to the same part of the room
    ///     there is: `.top` puts its top at the top, `.center` its middle in
    ///     the middle. Only how far down it is counts.
    public init(_ id: some Hashable & Sendable, anchor: UnitPoint = .center) {
        self.id = RowID(value: id)
        self.anchor = anchor
    }
}

/// What a row is scrolled to by.
///
/// It says nothing of whether a row is the same one as before, which
/// ``TimelineRow`` tells by itself.
struct RowID: Hashable, Sendable {
    let value: any Hashable & Sendable

    static func == (a: RowID, b: RowID) -> Bool {
        AnyHashable(a.value) == AnyHashable(b.value)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(AnyHashable(value))
    }
}
