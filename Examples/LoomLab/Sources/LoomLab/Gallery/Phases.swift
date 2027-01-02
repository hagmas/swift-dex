import Loom
import SwiftUI

/// A checkout whose messages are in phases, one of them inside another.
///
/// It expands a phase, then the one inside it, then collapses the first as the
/// next expands. A click on a title expands or collapses its phase as well: the
/// diagram only draws what it is told, and the scenario keeps what is expanded.
struct PhasesScenario: Scenario {
    static let name = "Phases"
    static let steps = 3

    let step: Int
    let routing: Line.Routing

    /// The phases a click has turned over from what the step says.
    @State private var clicked: Set<Checkout.Part> = []

    var body: some View {
        SequenceDiagramView(Checkout(shown: shown, expanded: expanded.symmetricDifference(clicked)) { clicked.formSymmetricDifference([$0]) })
            .nodeStyle(.frosty(.soda))
            .clusterStyle(.phase)
            .lineStyle(.iceCandy(cornerRadius: 6))
    }

    /// The phase the step expands.
    private var shown: Checkout.Part? {
        switch step {
        case 0: nil
        case 1: .payment
        case 2: .check
        default: .delivery
        }
    }

    private var expanded: Set<Checkout.Part> {
        switch step {
        case 0: []
        case 1: [.payment]
        case 2: [.payment, .check]
        default: [.check, .delivery]
        }
    }
}

private extension ClusterStyle {
    static let phase = ClusterStyle.frosty(.grape).with {
        $0.strokeWidth = 1.5
        $0.color(in: .grape)
    }

    /// Colours the style in `flavor`, dotted lightly, and leaves the rest of it.
    mutating func color(in flavor: IceCandy.Flavor) {
        fill = Dots(color: flavor.lightened(by: 0.78), ground: flavor.lightened(by: 0.96))
        stroke = flavor.color
        titleColor = flavor.deep
    }
}

private extension NodeID {
    static let customer = NodeID("customer")
    static let app = NodeID("app")
    static let orders = NodeID("orders")
    static let bank = NodeID("bank")
}

private struct Checkout: SequenceDiagram {
    enum Part {
        case payment, check, delivery
    }

    /// The phase to scroll to, if there is no room for all of them.
    var shown: Part?
    var expanded: Set<Part>
    var toggle: @MainActor @Sendable (Part) -> Void

    var participants: [any NodeContent] {
        TextNode(.customer, title: "Customer")
        TextNode(.app, title: "App")
        TextNode(.orders, title: "Orders")
        TextNode(.bank, title: "Bank")
    }

    var timeline: [TimelineRow] {
        Message(from: .customer, to: .app, "Buy")
        phase(.payment, "Payment") {
            Message(from: .app, to: .orders, "POST /orders")
            phase(.check, "Fraud check") {
                Message(from: .orders, to: .bank, "Charge the card")
                Message(from: .bank, to: .bank, "Look for fraud")
            }
            Message(from: .orders, to: .app, "201 Created")
        }
        phase(.delivery, "Delivery") {
            Message(from: .orders, to: .orders, "Pack")
            Message(from: .orders, to: .customer, "On its way")
        }
        .clusterStyle { $0.color(in: .orange) }
        Message(from: .app, to: .customer, "Thank you")
    }

    var scrollTarget: TimelineTarget? {
        shown.map { TimelineTarget($0) }
    }

    /// A phase whose title expands and collapses it.
    private func phase(_ part: Part, _ title: String, @TimelineBuilder rows: () -> [TimelineRow]) -> Phase {
        let isExpanded = expanded.contains(part)
        let toggle = toggle
        return Phase(isCollapsed: !isExpanded, rows: rows) {
            Button {
                withAnimation(.bouncy(duration: 0.8)) { toggle(part) }
            } label: {
                HStack(spacing: 6) {
                    // Turned rather than exchanged for one that points down,
                    // which SwiftUI holds up every frame to animate.
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Text(title)
                }
            }
            .buttonStyle(.plain)
        }
        .id(part)
    }
}
