# Loom

Figures of nodes and the lines between them, and sequence diagrams, in SwiftUI. Loom works in any SwiftUI view on macOS, with or without [SwiftDex](../SwiftDex/README.md).

![Figures of several kinds](https://github.com/user-attachments/assets/1dab43d2-ad0a-43b6-b0c7-0a677753e1a9)

- [A first figure](#a-first-figure)
- [Nodes](#nodes)
- [Arranging nodes](#arranging-nodes)
- [Lines](#lines)
- [Style](#style)
- [Changing a figure](#changing-a-figure)
- [Sequence diagrams](#sequence-diagrams)
- [On a slide](#on-a-slide)
- [Figures as images](#figures-as-images)

## A first figure

A `Figure` says where the nodes go, and which lines join them. `FigureView` draws it.

```swift
import Loom
import SwiftUI

struct Fetching: Figure {
    var arrangement: some FigureElement {
        Column(spacing: 56) {
            TextNode(.view, title: "View")
            TextNode(.model, title: "Model")
            Row(spacing: 40) {
                TextNode(.cache, title: "Cache")
                TextNode(.server, title: "Server")
            }
        }
    }

    var lines: [Line] {
        Line(from: .view, to: .model, label: "asks")
        Line(from: .model, to: .cache, .server)
    }
}

extension NodeID {
    static let view = NodeID("view")
    static let model = NodeID("model")
    static let cache = NodeID("cache")
    static let server = NodeID("server")
}

struct FetchingView: View {
    var body: some View {
        FigureView(Fetching(), routing: .orthogonal)
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}
```

![The view asks the model, which has a cache and a server](https://github.com/user-attachments/assets/8fd31630-42ef-4cb7-b856-33172ed993b3)

There are no coordinates. SwiftUI lays out the nodes, and the lines find their way between them.

The two styles, `.frosty` and `.iceCandy`, are not Loom's but [Loom Lab's](../../Examples/LoomLab/Sources/LoomLab/Theme), and most of the pictures on this page use them. Copy them, or make [your own](#style). Without the two lines, the figure is drawn in black and white.

## Nodes

`TextNode` holds a line of text. For anything else, make a `Node` with a SwiftUI view in it. Leave out the frame around it: that is the style's.

```swift
struct ServiceNode: Node {
    let id: NodeID
    var name: String
    var icon: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.largeTitle)
                .frame(height: 36)
            Text(name)
        }
    }
}

struct Syncing: Figure {
    var arrangement: some FigureElement {
        Row(spacing: 120) {
            ServiceNode(id: .view, name: "Phone", icon: "iphone")
            ServiceNode(id: .server, name: "Cloud", icon: "cloud")
                .nodeStyle(.frosty(.orange))
        }
    }

    var lines: [Line] {
        Line(from: .view, to: .server, label: "syncs", arrow: .both)
    }
}

struct SyncingView: View {
    var body: some View {
        FigureView(Syncing())
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}
```

![A phone and the cloud, with a line between them](https://github.com/user-attachments/assets/cf625980-f3fb-46b4-9c6e-9885eb0ca580)

A node can hold a whole figure, with a `FigureView` in its `body`.

## Arranging nodes

| | |
| --- | --- |
| `Row`, `Column` | Elements side by side, or one under another. They can be nested |
| `Cluster` | A box with a title around some elements. Lines can cross it, or go to the box itself |
| `Empty` | A gap the width of a node, to keep columns lined up |
| `Waypoint` | An invisible point to lead a line through |

A row is centered in its column. To line up a certain node instead, align the column on its spine, and put the node on it:

```swift
struct Backend: Figure {
    var arrangement: some FigureElement {
        Column(alignment: .columnSpine, spacing: 56) {
            TextNode(.view, title: "App")
            Cluster(.backend, title: "Backend") {
                Row(spacing: 40) {
                    TextNode(.server, title: "Server")
                        .aligned(on: .columnSpine)
                    TextNode(.cache, title: "Cache")
                }
            }
            .clusterStyle(.frosty(.grape))
        }
    }

    var lines: [Line] {
        Line(from: .view, to: .server)
        Line(from: .server, to: .cache)
    }
}

extension NodeID {
    static let backend = NodeID("backend")
}

struct BackendView: View {
    var body: some View {
        FigureView(Backend(), routing: .orthogonal)
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}
```

![The app right above the server it calls, in a box with its cache](https://github.com/user-attachments/assets/931d7271-9dce-48ec-bf83-6873ff6a5340)

`Row` has `.rowSpine` for the same.

## Lines

```swift
struct Retrying: Figure {
    var arrangement: some FigureElement {
        Column(spacing: 32) {
            Row(spacing: 72) {
                TextNode(.view, title: "View")
                Column(spacing: 32) {
                    TextNode(.model, title: "Model")
                    TextNode(.cache, title: "Cache")
                }
                TextNode(.server, title: "Server")
                    .nodeStyle(.frosty(.orange))
            }
            Waypoint(.detour, axis: .horizontal)
        }
    }

    var lines: [Line] {
        // One line that branches to two nodes.
        Line(from: .view, to: .model, .cache)
        // One that gathers from two, with an arrowhead at each end.
        Line(from: .model, .cache, to: .server, arrow: .both)
        // From one side of a node to one side of another, through a waypoint.
        Line(from: .view.bottom, to: .server.bottom, through: .detour, label: "directly")
        // Back to the same node.
        Line(looping: .server.trailing, label: "retries")
    }
}

extension NodeID {
    static let detour = NodeID("detour")
}

struct RetryingView: View {
    var body: some View {
        FigureView(Retrying(), routing: .orthogonal)
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}
```

![Lines that branch, gather, go around, and loop, at right angles](https://github.com/user-attachments/assets/1d725eda-248f-4145-9967-45503ae3caa6)

`FigureView`'s `routing` is how every line goes: `.straight`, `.orthogonal` with right angles, or `.curved`. A single line can have its own.

## Style

`NodeStyle`, `LineStyle` and `ClusterStyle` say how a figure looks. Set them on the figure, or on a node, a row, a column or a cluster in it.

```swift
extension NodeStyle {
    static let service = NodeStyle(
        shape: .capsule,
        fill: .blue.opacity(0.15),
        stroke: .blue
    )
}

extension LineStyle {
    static let traffic = LineStyle(color: .blue, cornerRadius: 10, flow: .dots)
    static let conforms = LineStyle(dash: [6, 4], arrowHead: .hollow)
}

struct StyledFetching: View {
    var body: some View {
        FigureView(Fetching(), routing: .orthogonal)
            .nodeStyle(.service)
            .lineStyle(.traffic)
    }
}
```

![The first figure in blue, with dots flowing along its lines](https://github.com/user-attachments/assets/a6b5c10a-7a72-48fc-ac30-1a685fbf092e)

- A node's `shape` is `.roundedRectangle(cornerRadius:)`, `.capsule`, `.circle`, `.ellipse`, `.diamond` or `.none`.
- To change only some of the style around a node or a cluster, give `nodeStyle` or `clusterStyle` a closure: `TextNode(.cache, title: "Cache").nodeStyle { $0.fill = .orange }`.
- The `fill` of a node or a cluster is a color, or any other `ShapeStyle`: a gradient, or one of your own.
- A line with a `flow` has `.dots` or `.dashes` moving along it.
- To style one line, give it a style of its own: `Line(from: .model, to: .cache, style: .conforms)`. To change only some of the figure's, give it a closure: `Line(from: .model, to: .cache) { $0.dash = [6, 4] }`.
- A label is drawn on `labelBackground`, white unless you change it. Set it to the color the figure is on.

## Changing a figure

A figure is a value. Give `FigureView` a different one in an animation: nodes that are new fade in, the others make room, and new lines are drawn.

```swift
struct Growing: Figure {
    var showsServer: Bool

    var arrangement: some FigureElement {
        Column(spacing: 56) {
            TextNode(.model, title: "Model")
            if showsServer {
                TextNode(.server, title: "Server")
                    .nodeStyle(.frosty(.orange))
            }
        }
    }

    var lines: [Line] {
        Line(from: .model, to: .server)
    }
}

struct GrowingView: View {
    @State private var showsServer = false

    var body: some View {
        FigureView(Growing(showsServer: showsServer))
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
            .figureAnimation(.phased)
            .onTapGesture {
                withAnimation(.bouncy) {
                    showsServer.toggle()
                }
            }
    }
}
```

![The server fades in, a line is drawn to it, and it goes again](https://github.com/user-attachments/assets/a3f8c2fd-9fde-456a-87ba-579b18c293d9)

A line to a node that is not there is not drawn, so `lines` needs no `if`.

With `.figureAnimation(.phased)`, lines wait until the nodes have settled. `.phased(linesFrom: 1)` starts them as soon as the nodes first get there, before a bouncy animation has settled, and `.phased(linesFrom: 0.8)` a little earlier still.

## Sequence diagrams

A `SequenceDiagram` has participants side by side, and the messages between them from the top down. `SequenceDiagramView` draws it.

```swift
struct Checkout: SequenceDiagram {
    var participants: [any NodeContent] {
        TextNode(.user, title: "User")
        TextNode(.app, title: "App")
        TextNode(.api, title: "API").nodeStyle(.frosty(.orange))
    }

    var timeline: [TimelineRow] {
        Message(from: .user, to: .app, "Buy")
        Message(from: .app, to: .api, "POST /pay")
        Message(from: .api, to: .api, "Validate")
        reply(from: .api, to: .app, "200 OK")
        reply(from: .app, to: .user, "Done")
    }

    func reply(from: NodeID, to: NodeID, _ label: String) -> Message {
        Message(from: from, to: to, label) { $0.dash = [5, 5] }
    }
}

extension NodeID {
    static let user = NodeID("user")
    static let app = NodeID("app")
    static let api = NodeID("api")
}

struct CheckoutView: View {
    var body: some View {
        SequenceDiagramView(Checkout())
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}
```

![Three participants, and the messages between them, replies dashed](https://github.com/user-attachments/assets/a4399dd7-69ee-447e-bde1-88af7e734b41)

- **Participants** can be any `Node`, and are styled as nodes are, with `nodeStyle`, around the diagram or on one of them. `SequenceDiagramView(Checkout(), participants: .aboveAndBelow)` shows them again below the timeline. Each is then drawn twice, and a view in one that keeps `@State` keeps it separately in each.
- **Messages** take the `lineStyle` around the diagram. A message can change it for itself, as `reply` does above, or be given a `style` of its own in its place.
- **Changes** animate as a figure's do. Add a message in an animation, and it is drawn in while the others make room. With `.figureAnimation(.phased)`, room is made first.
- A message is known by where it is written as well as by what it says, as SwiftUI's views are. The same message in the `if` and in the `else` is two, the second drawn in anew, so write one that stays outside of both.

### Phases

A `Phase` is a titled box around some of the messages, or around other phases. Collapsed, only its title shows.

```swift
struct Order: SequenceDiagram {
    var isDeliveryCollapsed = true

    var participants: [any NodeContent] {
        TextNode(.user, title: "User")
        TextNode(.app, title: "App")
        TextNode(.api, title: "API")
    }

    var timeline: [TimelineRow] {
        Message(from: .user, to: .app, "Buy")
        Phase("Payment") {
            Message(from: .app, to: .api, "POST /pay")
            Message(from: .api, to: .app, "200 OK")
        }
        .clusterStyle(.dotted(.grape))
        Phase("Delivery", isCollapsed: isDeliveryCollapsed) {
            Message(from: .api, to: .app, "On its way")
            Message(from: .app, to: .user, "Ding dong")
        }
        .clusterStyle(.dotted(.orange))
    }
}

extension ClusterStyle {
    static func dotted(_ flavor: IceCandy.Flavor) -> ClusterStyle {
        ClusterStyle(
            fill: Dots(color: flavor.lightened(by: 0.78), ground: flavor.lightened(by: 0.96)),
            stroke: flavor.color,
            strokeWidth: 1.5,
            cornerRadius: 22,
            titleColor: flavor.deep
        )
    }
}

struct OrderView: View {
    var body: some View {
        SequenceDiagramView(Order())
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
    }
}
```

![The payment in a dotted purple box, and the delivery in an orange one, collapsed to its title](https://github.com/user-attachments/assets/8d050d69-e8e8-48b0-be34-b8664e45490d)

A phase looks as a figure's clusters do, in the `clusterStyle` around the diagram, and can change it for itself. The phases in it keep the diagram's. Any `ShapeStyle` fills it: `Dots` is one of Loom Lab's.

It collapses nothing by itself: whoever makes the diagram keeps whether it is. To expand it with a click, give it a button for a title, where `isDeliveryCollapsed` is a `@Binding` of the diagram's:

```swift
Phase(isCollapsed: isDeliveryCollapsed) {
    Message(from: .api, to: .app, "On its way")
} title: {
    Button("Delivery") {
        withAnimation { isDeliveryCollapsed.toggle() }
    }
    .buttonStyle(.plain)
}
```

### A long timeline

When there is no room for all of the timeline, it scrolls by hand, and the participants stay. It moves by itself only to the diagram's `scrollTarget`: a row you gave an `id`, and the `anchor` to line it up by, the middle unless you say otherwise.

To point a phase out, scroll to it, and fade the others:

```swift
struct Story: SequenceDiagram {
    var step: Int

    var participants: [any NodeContent] {
        TextNode(.user, title: "User")
        TextNode(.app, title: "App")
        TextNode(.api, title: "API")
    }

    var timeline: [TimelineRow] {
        part(1, "Order", .soda) {
            Message(from: .user, to: .app, "Buy")
            Message(from: .app, to: .api, "POST /orders")
        }
        part(2, "Payment", .grape) {
            Message(from: .app, to: .api, "POST /pay")
            Message(from: .api, to: .app, "200 OK")
        }
        part(3, "Delivery", .orange) {
            Message(from: .api, to: .app, "On its way")
            Message(from: .app, to: .user, "Ding dong")
        }
    }

    var scrollTarget: TimelineTarget? {
        TimelineTarget(step)
    }

    func part(
        _ number: Int,
        _ title: String,
        _ flavor: IceCandy.Flavor,
        @TimelineBuilder rows: () -> [TimelineRow]
    ) -> Phase {
        Phase(title, rows: rows)
            .id(number)
            .clusterStyle(.dotted(flavor))
            .opacity(step == number ? 1 : 0.25)
    }
}

struct StoryView: View {
    var body: some View {
        SequenceDiagramView(Story(step: 2))
            .nodeStyle(.frosty(.soda))
            .lineStyle(.iceCandy(cornerRadius: 6))
            .frame(height: 340)
    }
}
```

![The payment in the middle of the timeline, with the order above it and the delivery below it faint](https://github.com/user-attachments/assets/9a1ae1c5-08da-4f05-b31b-2a83ef7c2856)

- The timeline moves in the animation the target is changed in, and keeps the target in its place as what is around it changes. It can then be scrolled by hand, and stays where it is left until the target changes.
- Adding a message or expanding a phase does not scroll to it. To show what was just added, make it the target: `TimelineTarget(step, anchor: .bottom)`, with the last message of each step given that step's `id`.
- Any `Hashable` value is an `id`, and only what is scrolled to needs one.
- The first row and the last get to the middle too, past the ends of the timeline. To have a diagram open with its first phase there, rather than move down to it, make it the target from the start.
- `SequenceDiagramView(Story(step: 2), overflow: .visible)` scrolls nothing, and draws all of the timeline past the room there is. `FigureRenderer` draws all of it too.

## On a slide

To change a figure with the clicks of a SwiftDex slide, draw it in an [`ActionReader`](../SwiftDex/README.md#actions-of-your-own), and make the figure from how far the action has come. [`AboutFigure.swift`](../../Examples/SwiftDexExample/Sources/Slides/Figures/AboutFigure.swift) in the example deck does this, and [`AboutSequence.swift`](../../Examples/SwiftDexExample/Sources/Slides/Figures/AboutSequence.swift) tells a sequence diagram a phase at a time.

If something flows along a figure's lines, hand it SwiftDex's `isStaticRendering`, for it to hold still in the slide's thumbnail and in a PDF:

```swift
struct PipelineView: View {
    @Environment(\.isStaticRendering) private var isStaticRendering

    var body: some View {
        FigureView(Pipeline())
            .isStaticRendering(isStaticRendering)
    }
}
```

Loom's sizes are in points, picked for text at 18 points. A slide is 1920 points wide, so give a figure on one a style with larger numbers.

## Figures as images

`FigureRenderer` draws a figure into an image just large enough for it.

```swift
@MainActor
func writeFigure(to url: URL) throws {
    var renderer = FigureRenderer(content: FigureView(Fetching()).background(.white))
    renderer.scale = 2
    renderer.margin = 24
    try renderer.pngData()?.write(to: url)
}
```

## More figures

`Examples/LoomLab` has flowcharts, class diagrams, state machines and more, each in a file of its own under [`Gallery`](../../Examples/LoomLab/Sources/LoomLab/Gallery). Run `make lab` to see them.
