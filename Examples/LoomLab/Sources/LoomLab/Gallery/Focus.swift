import Loom
import SwiftUI

/// A parcel sent back, in phases there is no room for all of.
///
/// After the whole of it, each step scrolls to the next phase, to have it in the
/// middle, and fades the others.
struct FocusScenario: Scenario {
    static let name = "Focus"
    static let steps = 4

    let step: Int
    let routing: Line.Routing

    var body: some View {
        SequenceDiagramView(Return(focus: step), rowSpacing: 44)
            .nodeStyle(.frosty(.soda))
            .clusterStyle(.frosty(.grape))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}

private extension NodeID {
    static let customer = NodeID("customer")
    static let shop = NodeID("shop")
    static let courier = NodeID("courier")
}

private struct Return: SequenceDiagram {
    /// Which phase to point out, from `1`, or `0` for none.
    var focus: Int

    var participants: [any NodeContent] {
        TextNode(.customer, title: "Customer")
        TextNode(.shop, title: "Shop")
        TextNode(.courier, title: "Courier")
    }

    var timeline: [TimelineRow] {
        phase(1, "Ask") {
            Message(from: .customer, to: .shop, "It does not fit")
            Message(from: .shop, to: .customer, "Send it back")
        }
        phase(2, "Collect") {
            Message(from: .shop, to: .courier, "Pick it up")
            Message(from: .courier, to: .customer, "Ring the bell")
            Message(from: .customer, to: .courier, "Hand it over")
        }
        phase(3, "Check") {
            Message(from: .courier, to: .shop, "Deliver")
            Message(from: .shop, to: .shop, "Look it over")
        }
        phase(4, "Refund") {
            Message(from: .shop, to: .customer, "Pay it back")
            Message(from: .customer, to: .shop, "Order a larger one")
        }
    }

    var scrollTarget: TimelineTarget? {
        TimelineTarget(focus)
    }

    private func phase(_ number: Int, _ title: String, @TimelineBuilder rows: () -> [TimelineRow]) -> Phase {
        Phase(title, rows: rows)
            .id(number)
            .opacity(focus == 0 || focus == number ? 1 : 0.25)
    }
}
