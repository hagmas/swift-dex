import Loom
import SwiftUI

/// An order placed, paid for and sent, as the messages that pass between four
/// participants.
///
/// It grows with each step until there is no room for all of it, and then
/// scrolls to what the step added last.
struct SequenceScenario: Scenario {
    static let name = "Sequence"
    static let steps = 4

    let step: Int
    let routing: Line.Routing

    var body: some View {
        SequenceDiagramView(Order(step: step), participants: .aboveAndBelow)
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}

private extension NodeID {
    static let customer = NodeID("customer")
    static let app = NodeID("app")
    static let orders = NodeID("orders")
    static let bank = NodeID("bank")
}

private struct Order: SequenceDiagram {
    /// How far the order has come: looked up, placed, paid for, being packed,
    /// and on its way.
    var step: Int

    var participants: [any NodeContent] {
        Person(id: .customer, name: "Customer")
        TextNode(.app, title: "App")
        TextNode(.orders, title: "Orders")
        if step >= 2 {
            // Someone else's, unlike the rest.
            TextNode(.bank, title: "Bank").nodeStyle(.frosty(.orange))
        }
    }

    var timeline: [TimelineRow] {
        Message(from: .customer, to: .app, "Open")
        Message(from: .app, to: .orders, "GET /cart")
        reply(from: .orders, to: .app, "3 items").id(0)
        if step >= 1 {
            Message(from: .customer, to: .app, "Buy")
            Message(from: .app, to: .orders, "POST /orders")
            Message(from: .orders, to: .orders, "Check the stock").id(1)
        }
        if step >= 2 {
            Message(from: .orders, to: .bank, "Charge the card")
            Message(from: .bank, to: .bank, "Look for fraud")
            reply(from: .bank, to: .orders, "Paid").id(2)
        }
        if step >= 3 {
            reply(from: .orders, to: .app, "201 Created")
            reply(from: .app, to: .customer, "Thank you")
            Message(from: .orders, to: .orders, "Pack").id(3)
        }
        if step >= 4 {
            Message(from: .orders, to: .customer, "On its way, with a link to follow it by")
            Message(from: .customer, to: .app, "Open")
            Message(from: .app, to: .orders, "GET /orders/42")
            reply(from: .orders, to: .app, "Two streets away").id(4)
        }
    }

    /// The last of what the step added.
    var scrollTarget: TimelineTarget? {
        TimelineTarget(step, anchor: .bottom)
    }

    /// An answer, drawn as this diagram draws them: dashed.
    private func reply(from: NodeID, to: NodeID, _ label: String) -> Message {
        Message(from: from, to: to, label) { $0.dash = [$0.width * 3, $0.width * 3] }
    }
}

/// A participant who is a person rather than a program.
private struct Person: Node {
    let id: NodeID
    var name: String

    var body: some View {
        Label(name, systemImage: "person.fill")
    }
}
