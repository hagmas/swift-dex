import Loom
import SwiftDex
import SwiftUI

/// A sequence diagram taller than the slide, told a phase at a time.
///
/// It opens with the first phase in the middle and all of them alike. The first
/// click fades the others, and each after that brings the next phase to the
/// middle.
struct AboutSequence: StandardLayoutSlide {
    @ViewBuilder
    var head: some View {
        "Sequence diagrams"
    }

    var body: some View {
        Ordering(elementID: .element(0))
    }

    @ActionContainerBuilder
    var actionContainer: ActionContainer {
        Follow(.element(0))
    }
}

/// An action that does nothing but count the clicks it has been given.
private struct Follow: Action {
    let elementID: ElementID

    init(_ elementID: ElementID) {
        self.elementID = elementID
    }
}

private struct Ordering: View {
    let elementID: ElementID

    var body: some View {
        ActionReader(Follow.self, elementID: elementID, clicks: Pizza.Part.allCases.count) { progress in
            SequenceDiagramView(Pizza(focus: focus(progress)), spacing: 90, rowSpacing: 26)
                .nodeStyle(.participant)
                .lineStyle(.message)
                .clusterStyle(.phase)
        } animation: { _ in
            .smooth(duration: 0.7)
        }
    }

    /// The part of the order the slide has come to, if it has started.
    private func focus(_ progress: ActionProgress<Follow>) -> Pizza.Part? {
        switch progress {
        case .idle(let previous, _):
            previous == nil ? nil : Pizza.Part.allCases.last

        case .active(_, let step):
            Pizza.Part(rawValue: step)

        case .completed:
            Pizza.Part.allCases.last
        }
    }
}

private extension NodeStyle {
    /// Narrow enough for five of them to stand side by side.
    static let participant = NodeStyle.slide.with { style in
        style.minWidth = 240
        style.padding.top = 20
        style.padding.bottom = 20
    }
}

private extension LineStyle {
    /// Its words stand on their arrow, over a phase's box, which shows through.
    static let message = LineStyle(
        color: .white.opacity(0.8),
        width: 1.4,
        cornerRadius: 6,
        labelColor: .white.opacity(0.9),
        labelBackground: .clear
    )
    .onSlide()
}

private extension ClusterStyle {
    static let phase = ClusterStyle(
        strokeWidth: 2.5,
        cornerRadius: 24,
        padding: EdgeInsets(top: 16, leading: 36, bottom: 24, trailing: 36),
        titleSize: 32,
        titleSpacing: 14
    )
}

private extension NodeID {
    static let you = NodeID("you")
    static let app = NodeID("app")
    static let bank = NodeID("bank")
    static let kitchen = NodeID("kitchen")
    static let rider = NodeID("rider")
}

private struct Pizza: SequenceDiagram {
    /// The parts of an order, by the click that comes to each.
    enum Part: Int, CaseIterable {
        case browse = 1
        case order, pay, bake, deliver, eat
    }

    /// The part to point out, or `nil` to show them all alike.
    var focus: Part?

    var participants: [any NodeContent] {
        TextNode(.you, title: "You")
        TextNode(.app, title: "App")
        TextNode(.bank, title: "Bank")
        TextNode(.kitchen, title: "Kitchen")
        TextNode(.rider, title: "Rider")
    }

    var timeline: [TimelineRow] {
        phase(.browse, "Browse", .auroraBlue) {
            Message(from: .you, to: .app, "I'm hungry")
            Message(from: .app, to: .kitchen, "What's good today?")
            reply(from: .kitchen, to: .app, "Everything")
            reply(from: .app, to: .you, "42 pizzas")
        }
        phase(.order, "Order", .auroraViolet) {
            Message(from: .you, to: .app, "One margherita")
            Message(from: .app, to: .kitchen, "Any dough left?")
            reply(from: .kitchen, to: .app, "Plenty")
        }
        phase(.pay, "Pay", .auroraRose) {
            Message(from: .app, to: .bank, "Charge the card")
            Message(from: .bank, to: .bank, "Look for fraud")
            reply(from: .bank, to: .app, "Paid")
        }
        phase(.bake, "Bake", .auroraBlue) {
            Message(from: .app, to: .kitchen, "Fire it up")
            Message(from: .kitchen, to: .kitchen, "90 seconds at 450°")
            Message(from: .kitchen, to: .rider, "It's hot, run")
        }
        phase(.deliver, "Deliver", .auroraViolet) {
            Message(from: .rider, to: .app, "Two streets away")
            Message(from: .app, to: .you, "Put the plates out")
            Message(from: .rider, to: .you, "Ding dong")
        }
        phase(.eat, "Eat", .auroraRose) {
            Message(from: .you, to: .you, "Yum")
            Message(from: .you, to: .app, "Five stars")
            Message(from: .app, to: .kitchen, "They loved it")
        }
    }

    /// In the middle from the start, for the first click to move nothing.
    var scrollTarget: TimelineTarget? {
        TimelineTarget(focus ?? .browse)
    }

    /// An answer, dashed.
    private func reply(from: NodeID, to: NodeID, _ label: String) -> Message {
        Message(from: from, to: to, label) { $0.dash = [12, 10] }
    }

    /// A part of the order in a color of its own, faint while another is
    /// pointed out.
    private func phase(
        _ part: Part,
        _ title: String,
        _ color: Color,
        @TimelineBuilder rows: () -> [TimelineRow]
    ) -> Phase {
        Phase(title, rows: rows)
            .id(part)
            .clusterStyle {
                $0.fill = color.opacity(0.12)
                $0.stroke = color
                $0.titleColor = color
            }
            .opacity(focus == nil || focus == part ? 1 : 0.25)
    }
}

#Preview {
    SlidePreview(slide: AboutSequence(), deckStyle: MyDeckStyle.self)
}
